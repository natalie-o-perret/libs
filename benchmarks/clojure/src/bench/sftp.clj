(ns bench.sftp
  (:refer-clojure :exclude [run!])
  (:require [bench.files :as files]
            [bench.measure :refer [compare! selected?]]
            [clojure.java.io :as io]
            [clojure-libs.protocols.sftp.backend :as backend]
            [clojure-libs.protocols.sftp.client :as client]
            [clojure-libs.protocols.sftp.daemon :as daemon]
            [clojure-libs.protocols.sftp.wire :as wire])
  (:import [java.io ByteArrayOutputStream]
           [java.nio ByteBuffer]
           [java.nio.file Files LinkOption]
           [java.nio.file.attribute PosixFileAttributes]
           [java.security KeyPair KeyPairGenerator]
           [org.apache.sshd.client SshClient]
           [org.apache.sshd.client.keyverifier RequiredServerKeyVerifier]
           [org.apache.sshd.client.session ClientSession]
           [org.apache.sshd.common.file.virtualfs VirtualFileSystemFactory]
           [org.apache.sshd.common.keyprovider KeyIdentityProvider KeyPairProvider]
           [org.apache.sshd.server SshServer]
           [org.apache.sshd.server.auth.password UserAuthPasswordFactory]
           [org.apache.sshd.sftp.client SftpClient SftpClientFactory]
           [org.apache.sshd.sftp.server SftpSubsystemFactory$Builder]))

(def host "127.0.0.1")
(def password "bench-fixture-access-2026")

(defn- native-server ^SshServer [{:keys [root key-provider users]}]
  (doto (SshServer/setUpDefaultServer)
    (.setHost host)
    (.setPort 0)
    (.setKeyPairProvider key-provider)
    (.setUserAuthFactories [UserAuthPasswordFactory/INSTANCE])
    (.setPasswordAuthenticator (daemon/credentials-authenticator users))
    (.setFileSystemFactory (VirtualFileSystemFactory. (.toPath ^java.io.File root)))
    (.setSubsystemFactories [(.build (SftpSubsystemFactory$Builder.))])
    (.start)))

(defn- session ^ClientSession [^SshClient ssh ^SshServer srv]
  (let [conn (.getSession (.verify (.connect ssh "bench" host (.getPort srv)) (long 10000)))]
    (.addPasswordIdentity conn password)
    (.verify (.auth conn) (long 10000))
    conn))

(defn- native-client ^SftpClient [^ClientSession session]
  (.createSftpClient (SftpClientFactory/instance) session (int 3)))

(defn- remote-cases [^KeyPair pair options]
  (with-open [ssh (doto (SshClient/setUpDefaultClient)
                    (.setKeyIdentityProvider KeyIdentityProvider/EMPTY_KEYS_PROVIDER)
                    (.setServerKeyVerifier (RequiredServerKeyVerifier. (.getPublic pair)))
                    (.start))
              srv (daemon/start! options)
              conn (session ssh (:server srv))
              remote (native-client conn)]
    ;; First hold the server fixed, then hold the client implementation fixed.
    (when (selected? 50)
      (with-open [channel (.createSubsystemChannel conn "sftp")]
        (.verify (.open channel) (long 10000))
        (with-open [local (client/connect (.getInvertedOut channel) (.getInvertedIn channel))]
          (compare! 50 "Client STAT size over established SSH, same SFTP v3 daemon" "MINA SFTP client"
                    #(:size (client/stat local "/payload"))
                    #(.getSize (.stat remote "/payload"))))))
    (when (selected? 51)
      (with-open [other (native-server options)
                  other-conn (session ssh other)
                  other-client (native-client other-conn)]
        (compare! 51 "Server STAT size over established SSH, same MINA v3 client" "MINA SFTP subsystem"
                  #(.getSize (.stat remote "/payload"))
                  #(.getSize (.stat other-client "/payload")))))))

(defn run! []
  (let [payload (byte-array (map unchecked-byte (range 1024)))]
    (compare! 49 "Frame 1024 payload bytes with SFTP type and length" "JDK ByteBuffer"
              #(let [out (ByteArrayOutputStream.)]
                 (wire/write-packet! out 103 payload)
                 (.toByteArray out))
              #(.array (doto (ByteBuffer/allocate (+ 5 (alength payload)))
                         (.putInt (inc (alength payload))) (.put (byte 103)) (.put payload)))
              #(ByteBuffer/wrap %)))
  (files/temporary-directory
   (fn [root]
     (let [file (io/file root "payload")
           _ (spit file "SFTP benchmark")
           path (.toPath file)
           nofollow (into-array LinkOption [LinkOption/NOFOLLOW_LINKS])
           pair (.generateKeyPair (doto (KeyPairGenerator/getInstance "RSA") (.initialize 2048)))
           options {:root root :key-provider (KeyPairProvider/wrap (into-array KeyPair [pair]))
                    :port 0 :host host :users {"bench" password}}]
       (when (or (selected? 50) (selected? 51)) (remote-cases pair options))
       (with-open [fs (backend/filesystem root)]
         (compare! 52 "Read file size from POSIX attributes below a fixed root" "JDK NIO NOFOLLOW_LINKS"
                   #(:size (backend/stat-path fs "/payload" false))
                   #(.size (Files/readAttributes path PosixFileAttributes nofollow))))
       (compare! 53 "Start and stop SSH listener with password auth and SFTP" "MINA SSHD"
                 #(with-open [server (daemon/start! options)] (pos? (.getPort ^SshServer (:server server))))
                 #(with-open [server (native-server options)] (pos? (.getPort server))))))))

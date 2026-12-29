(ns bench.ftp
  (:refer-clojure :exclude [run!])
  (:require [bench.files :as files]
            [bench.measure :refer [compare! selected?]]
            [clojure.java.io :as io]
            [clojure.java.shell :as shell]
            [clojure-libs.protocols.ftp.client :as client]
            [clojure-libs.protocols.ftp.client.ftps :as ftps]
            [clojure-libs.protocols.ftp.config :as config]
            [clojure-libs.protocols.ftp.ftp :as ftp]
            [clojure-libs.protocols.ftp.server :as server]
            [clojure-libs.protocols.ftp.server.auth :as auth]
            [clojure-libs.protocols.ftp.server.fs :as fs]
            [clojure-libs.protocols.irc.transport :as transport])
  (:import [java.io ByteArrayOutputStream]
           [java.nio ByteBuffer]
           [javax.net.ssl SSLContext]
           [org.apache.commons.net.ftp FTP FTPClient FTPSClient]
           [org.apache.ftpserver FtpServerFactory]
           [org.apache.ftpserver.listener ListenerFactory]
           [org.tomlj Toml]))

(def credentials {:user "bench" :password "fixture-password"})
(def users [{:name (:user credentials) :password (:password credentials)}])

(defn- retrieve [^FTPClient connection library?]
  (let [out (ByteArrayOutputStream.)]
    (if library?
      (client/download! connection "payload" out)
      (when-not (.retrieveFile connection "payload" out)
        (throw (ex-info "FTP download failed" {}))))
    (.toByteArray out)))

(defn- direct-login [{:keys [host port user password ssl-context]}]
  (let [client (doto (FTPSClient. false ^SSLContext ssl-context)
                 (.setEndpointCheckingEnabled true)
                 (.setEnabledProtocols (into-array String ["TLSv1.3" "TLSv1.2"]))
                 (.setControlEncoding "UTF-8")
                 (.setUseEPSVwithIPv4 true)
                 (.setConnectTimeout 10000)
                 (.setDefaultTimeout 10000))]
    (try
      (.connect client ^String host (int port))
      (.execPBSZ client 0)
      (.execPROT client "P")
      (when-not (and (.login client user password) (.setFileType client FTP/BINARY_FILE_TYPE))
        (throw (ex-info "FTPS login failed" {})))
      (let [reply (.getReplyCode client)] (.logout client) reply)
      (finally (.disconnect client)))))

(defn- tls-login [base options]
  (let [store (str (io/file base "server.p12"))
        password (:password credentials)
        generated (shell/sh (str (System/getProperty "java.home") "/bin/keytool")
                            "-genkeypair" "-alias" "bench" "-keyalg" "EC" "-groupname" "secp256r1"
                            "-validity" "1" "-dname" "CN=localhost" "-ext" "SAN=dns:localhost"
                            "-storetype" "PKCS12" "-keystore" store "-storepass" password "-noprompt")]
    (when-not (zero? (:exit generated)) (throw (ex-info "Unable to create TLS fixture" generated)))
    (with-open [srv (server/start! (assoc options :tls {:mode :explicit :keystore store :password password}))]
      (let [context (transport/tls-context {:trust-store store :trust-password password})
            opts (merge credentials (server/address srv) {:host "localhost" :ssl-context context})]
        (compare! 34 "Explicit FTPS loopback login, binary mode and logout" "Commons Net FTPSClient"
                  #(let [c (ftps/connect opts)]
                     (try (.getReplyCode ^FTPClient c) (finally (client/close! c))))
                  #(direct-login opts))))))

(defn- direct-server [root]
  (let [listener (.createListener (doto (ListenerFactory.) (.setServerAddress "127.0.0.1") (.setPort 0)))
        factory (doto (FtpServerFactory.)
                  (.addListener "default" listener)
                  (.setUserManager (auth/static-users root users))
                  (.setFileSystem (fs/factory root)))
        server (.createServer factory)]
    (try (.start server) (pos? (.getPort listener))
         (finally (.stop server)))))

(defn run! []
  (let [reply {:code 229 :text "Entering Extended Passive Mode (|||41921|)"}]
    (compare! 32 "Read port from a pipe-delimited EPSV reply" "Clojure regex"
              #(ftp/parse-epsv-reply reply)
              #(parse-long (second (re-find #"\(\|\|\|([0-9]+)\|\)" (:text reply))))))
  (files/temporary-directory
   (fn [base]
     (let [root (doto (io/file base "pub") (.mkdir))
           opts {:root root :users users :port 0 :host "127.0.0.1"}]
       (when (selected? 33)
         (with-open [out (io/output-stream (io/file root "payload"))]
           (.write out (byte-array (map unchecked-byte (range 4096)))))
         (with-open [srv (server/start! opts)]
           (client/with-client [conn (merge credentials (server/address srv))]
             (compare! 33 "Download 4 KiB via passive loopback FTP" "Commons Net FTPClient"
                       #(retrieve conn true) #(retrieve conn false) #(ByteBuffer/wrap %)))))
       (when (selected? 34) (tls-login base opts))
       (compare! 35 "Start and stop rooted FTP listener on loopback" "Apache FtpServer"
                 #(with-open [srv (server/start! opts)] (pos? (:port (server/address srv))))
                 #(direct-server root))
       (let [user-manager (auth/static-users root users)
             homes {"bench" (.getCanonicalPath root)}]
         (compare! 36 "Resolve FTP user home by case-insensitive name" "Clojure map + Locale.ROOT"
                   #(.getHomeDirectory (.getUserByName ^org.apache.ftpserver.ftplet.UserManager user-manager "BENCH"))
                   #(get homes (.toLowerCase "BENCH" java.util.Locale/ROOT)))))))
  (let [text "[server]\nhost='127.0.0.1'\nport=2121\nname='test'\n"]
    (compare! 37 "Parse FTP TOML and read listener fields" "TomlJ"
              #(select-keys (config/parse text) [:host :port :name])
              #(let [parsed (Toml/parse ^String text)]
                 {:host (.getString parsed "server.host")
                  :port (.getLong parsed "server.port")
                  :name (.getString parsed "server.name")}))))

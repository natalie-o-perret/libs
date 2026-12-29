(ns bench.torrent
  (:refer-clojure :exclude [run!])
  (:require [bench.files :as files]
            [bench.measure :as m]
            [clojure.java.io :as io]
            [clojure.string :as str]
            [clojure-libs.protocols.torrent.bencode :as b]
            [clojure-libs.protocols.torrent.bitfield :as bitfield]
            [clojure-libs.protocols.torrent.cli :as cli]
            [clojure-libs.protocols.torrent.metainfo :as metainfo]
            [clojure-libs.protocols.torrent.output :as output]
            [clojure-libs.protocols.torrent.peer :as peer]
            [clojure-libs.protocols.torrent.piece :as piece]
            [clojure-libs.protocols.torrent.tracker :as tracker])
  (:import [com.turn.ttorrent.bcodec BDecoder BEValue]
           [com.turn.ttorrent.client Handshake]
           [com.turn.ttorrent.common Peer Torrent]
           [com.turn.ttorrent.common.protocol.http HTTPAnnounceResponseMessage]
           [java.nio ByteBuffer]
           [java.nio.file CopyOption Files Path StandardCopyOption]
           [java.nio.file.attribute FileAttribute]
           [java.security MessageDigest]
           [java.util Arrays BitSet]))

(defn- payload-dict [^bytes data]
  (let [d (b/decode data)]
    [(b/lookup d "count") (ByteBuffer/wrap (b/lookup d "payload"))]))

(defn- t-dict [^bytes data]
  (let [d (.getMap (BDecoder/bdecode (ByteBuffer/wrap data)))]
    [(.getLong ^BEValue (get d "count")) (ByteBuffer/wrap (.getBytes ^BEValue (get d "payload")))]))

(defn- t-response [^bytes wire]
  (let [r (HTTPAnnounceResponseMessage/parse (ByteBuffer/wrap wire))]
    [(.getInterval r) (.getComplete r) (.getIncomplete r)
     (mapv (fn [^Peer p] {:host (.getIp p) :port (.getPort p)}) (.getPeers r))]))

(defn- metadata [^bytes data]
  (let [{:keys [info info-hash]} (metainfo/decode data)]
    [(:name info) (metainfo/total-length info) (ByteBuffer/wrap info-hash)]))

(defn- t-metadata [^bytes data]
  (let [t (Torrent. data false)]
    [(.getName t) (.getSize t) (ByteBuffer/wrap (.getInfoHash t))]))

(defn- verified-piece! []
  (let [first-block (byte-array 16384 (byte 23))
        last-block (byte-array 16384 (byte 41))
        hash (metainfo/sha1 (byte-array (concat first-block last-block)))]
    (m/compare! 59 "Assemble two 16 KiB blocks in reverse order and verify SHA-1" "JDK arraycopy and MessageDigest"
                #(let [p (piece/create 0 hash 32768)]
                   (piece/store! p 16384 last-block)
                   (piece/store! p 0 first-block)
                   (piece/verified-data p))
                #(let [data (byte-array 32768)]
                   (System/arraycopy last-block 0 data 16384 16384)
                   (System/arraycopy first-block 0 data 0 16384)
                   (when-not (Arrays/equals hash (.digest (MessageDigest/getInstance "SHA-1") data))
                     (throw (ex-info "Invalid piece" {})))
                   (aclone data))
                (fn [data] (ByteBuffer/wrap data)))))

(defn- publish! [^Path dest names]
  (let [attrs (make-array FileAttribute 0)
        temp (Files/createDirectory (.resolveSibling dest "tree.part") attrs)]
    (doseq [^String name names] (Files/createFile (.resolve temp name) attrs))
    (Files/move temp dest (into-array CopyOption [StandardCopyOption/ATOMIC_MOVE]))))

(defn- inspect-and-delete! [^Path dest]
  (let [files (vec (.listFiles (.toFile dest)))
        sizes (into {} (map (fn [^java.io.File f] [(.getName f) (.length f)]) files))]
    (doseq [f files] (io/delete-file f))
    (Files/delete dest)
    sizes))

(defn- storage! [root]
  (let [names (mapv #(str "part" %) (range 8))
        dest (.toPath (io/file root "tree"))
        meta (metainfo/decode
              (b/encode {"info" {"name" "tree" "piece length" 16384 "pieces" (byte-array 0)
                                 "files" (mapv (fn [n] {"length" 0 "path" [n]}) names)}}))]
    (m/compare! 60 "Stage, publish, stat and remove 8 empty torrent files" "JDK Files atomic move"
                #(do (output/download! meta dest) (inspect-and-delete! dest))
                #(do (publish! dest names) (inspect-and-delete! dest)))))

(defn- t-info [^Path file]
  (let [data (Files/readAllBytes file)
        t (Torrent. data false)
        m (.getMap (BDecoder/bdecode (ByteBuffer/wrap data)))
        info (.getMap ^BEValue (get m "info"))
        trackers (mapcat seq (.getAnnounceList t))]
    (with-out-str
      (println "Name:        " (.getName t))
      (println "InfoHash:    " (str/lower-case (.getHexInfoHash t)))
      (println "PieceLength: " (.getLong ^BEValue (get info "piece length")))
      (println "Pieces:      " (quot (alength (.getBytes ^BEValue (get info "pieces"))) 20))
      (println "TotalLength: " (.getSize t))
      (println "Announce:    " (str (first trackers)))
      (println "Trackers:")
      (doseq [url trackers] (println " " (str url))))))

(defn run! []
  (let [d (b/encode {"count" 1024 "payload" (byte-array 1024 (byte -1))})
        t (b/encode {"announce" "http://127.0.0.1:8080/announce"
                     "info" {"name" "payload.bin" "length" 16384 "piece length" 16384
                             "pieces" (metainfo/sha1 (byte-array 16384))}})
        hash (:info-hash (metainfo/decode t))
        id (b/bytes "-CL0001-123456789012")
        bits (byte-array (map unchecked-byte (range 1 129)))
        peers (byte-array (mapcat #(vector 127 0 0 % 27 1) (range 1 9)))
        resp (b/encode {"interval" 120 "complete" 1 "incomplete" 2 "peers" peers})]
    (m/compare! 54 "Decode bencoded count and 1 KiB binary payload" "ttorrent BDecoder"
                #(payload-dict d) #(t-dict d))
    (m/compare! 55 "Read torrent name, length and info hash from bytes" "ttorrent Torrent"
                #(metadata t) #(t-metadata t))
    (m/compare! 56 "Count available pieces in a 1,024-bit field" "JDK BitSet.valueOf and cardinality"
                #(bitfield/count bits) #(.cardinality (BitSet/valueOf bits)))
    (m/compare! 57 "Parse tracker counts, interval and 8 compact IPv4 peers" "ttorrent HTTPAnnounceResponseMessage"
                #(let [{:keys [interval complete incomplete peers]} (tracker/parse-response resp)]
                   [interval complete incomplete peers])
                #(t-response resp))
    (m/compare! 58 "Encode a 68-byte BitTorrent handshake" "ttorrent Handshake.craft"
                #(ByteBuffer/wrap (peer/handshake-bytes hash id))
                #(.getData (Handshake/craft hash id)))
    (verified-piece!)
    (when (some m/selected? [60 61])
      (files/temporary-directory
       (fn [root]
         (when (m/selected? 60) (storage! root))
         (let [file (io/file root "test.torrent")
               args ["info" (str file)]
               path (.toPath file)]
           (io/copy t file)
           (m/compare! 61 "Read single-file torrent and render the info command" "ttorrent Torrent and BDecoder"
                       #(with-out-str (cli/run args)) #(t-info path))))))))

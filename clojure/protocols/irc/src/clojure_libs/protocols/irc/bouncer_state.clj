(ns clojure-libs.protocols.irc.bouncer-state
  "Bounded replay snapshots. Call save! under the bouncer's delivery lock."
  (:require [clojure.edn :as edn]
            [clojure.string :as str]
            [clojure-libs.protocols.irc.history :as history]
            [clojure-libs.protocols.irc.message :as message])
  (:import [java.io FileOutputStream PushbackReader]
           [java.nio.channels FileChannel]
           [java.nio.charset StandardCharsets]
           [java.nio.file Files LinkOption OpenOption Path StandardCopyOption StandardOpenOption]
           [java.nio.file.attribute FileAttribute]
           [java.time Instant]))

(def device-limit 64)
(defn device-id? [id]
  (boolean (and (string? id) (re-matches #"[A-Za-z0-9_-]{1,32}" id))))

(def ^:private max-bytes (* 64 1024 1024))

(defn- check! [ok]
  (when-not ok (throw (ex-info "Invalid IRC bouncer snapshot" {}))))

(defn- restore-entry [[time target line :as entry]]
  (check! (and (vector? entry) (= 3 (count entry)) (string? time) (string? target)
               (<= (message/utf8-size target) 510) (string? line)))
  (let [msg (message/parse line)]
    (check! (#{"PRIVMSG" "NOTICE"} (:command msg)))
    {:time (Instant/parse time) :target target :message msg}))

(defn- restore [{:keys [nick channels position cursors messages]} config]
  (check! (and (message/valid-nick? nick)
               (vector? channels) (every? message/valid-channel? channels)
               (<= (count channels) (:max-channels-per-network config 32))
               (vector? messages) (<= (count messages) 10000)
               (integer? position) (<= (count messages) position Long/MAX_VALUE)
               (map? cursors) (<= (count cursors) device-limit)
               (every? device-id? (keys cursors))
               (every? #(and (integer? %) (<= 0 % position)) (vals cursors))))
  {:nick nick :position position :cursors cursors
   :confirmed (into {} (map #(vector (message/casefold %) %) channels))
   :entries (mapv restore-entry (take-last (:history-limit config) messages))})

(defn- load-sessions [^Path path config]
  (if (Files/notExists path (make-array LinkOption 0))
    {}
    (do
      (check! (and (Files/isRegularFile path (into-array LinkOption [LinkOption/NOFOLLOW_LINKS]))
                   (<= (Files/size path) max-bytes)))
      (with-open [r (PushbackReader. (Files/newBufferedReader path))]
        (let [{:keys [version sessions]} (edn/read r)]
          (check! (and (= version 1) (map? sessions) (= ::end (edn/read {:eof ::end} r))))
          (into {} (for [[[account network :as k] snapshot] sessions
                         :when (get-in config [:users account :networks network])]
                     (do (check! (and (vector? k) (= 2 (count k))))
                         [k (restore snapshot config)]))))))))

(defn open! [{:keys [state-file] :as config}]
  (when (some? state-file)
    (when-not (and (string? state-file) (not (str/blank? state-file)))
      (throw (ex-info "Expected a bouncer state file path" {})))
    (let [path (.toAbsolutePath (Path/of state-file (make-array String 0)))
          lock-path (.resolveSibling path (str (.getFileName path) ".lock"))
          channel (FileChannel/open lock-path (into-array OpenOption [StandardOpenOption/CREATE StandardOpenOption/WRITE
                                                                      LinkOption/NOFOLLOW_LINKS]))]
      (try
        (when-not (.tryLock channel) (throw (ex-info "Bouncer state file already in use" {})))
        (check! (not (Files/isSymbolicLink path)))
        {:path path :channel channel :initial (atom (load-sessions path config))}
        (catch Throwable e (.close channel) (throw e))))))

(defn close! [store]
  (when store (.close ^FileChannel (:channel store))))

(defn- snapshot [{:keys [nick confirmed position cursors history entries]}]
  ;; Never serialise a runtime, connection, credential or JOIN key.
  {:nick nick :channels (vec (vals confirmed)) :position position :cursors cursors
   :messages (mapv (fn [{:keys [time target message]}] [(str time) target (message/format message)])
                   (or entries (history/snapshot history)))})

(defn save! [{:keys [store sessions]}]
  (when store
    (let [^Path path (:path store)
          ;; Networks that have not yet connected still own their saved history.
          all (merge @(:initial store) @sessions)
          data {:version 1 :sessions (update-vals all snapshot)}
          bytes (.getBytes (pr-str data) StandardCharsets/UTF_8)]
      (when (> (alength bytes) max-bytes) (throw (ex-info "Bouncer snapshot exceeds 64 MiB" {})))
      (let [temp (Files/createTempFile (.getParent path) ".ircb-" ".tmp" (make-array FileAttribute 0))]
        (try
          (with-open [out (FileOutputStream. (.toFile temp))]
            (.write out bytes)
            (.sync (.getFD out)))
          (Files/move temp path (into-array StandardCopyOption [StandardCopyOption/ATOMIC_MOVE
                                                                StandardCopyOption/REPLACE_EXISTING]))
          (finally (Files/deleteIfExists temp)))))))

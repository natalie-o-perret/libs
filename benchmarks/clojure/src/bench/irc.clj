(ns bench.irc
  (:refer-clojure :exclude [run!])
  (:require [bench.files :as files]
            [bench.measure :refer [compare! selected?]]
            [clojure.edn :as edn]
            [clojure.java.io :as io]
            [clojure.string :as str]
            [clojure-libs.protocols.irc.bouncer-state :as bouncer-state]
            [clojure-libs.protocols.irc.client :as client]
            [clojure-libs.protocols.irc.config :as config]
            [clojure-libs.protocols.irc.dcc :as dcc]
            [clojure-libs.protocols.irc.history :as history]
            [clojure-libs.protocols.irc.message :as msg]
            [clojure-libs.protocols.irc.router :as router]
            [clojure-libs.protocols.irc.sasl :as sasl]
            [clojure-libs.protocols.irc.server :as server]
            [clojure-libs.protocols.irc.transport :as transport]
            [clojure-libs.protocols.irc.xdcc :as xdcc])
  (:import [java.io BufferedReader ByteArrayInputStream InputStreamReader OutputStreamWriter]
           [java.net InetSocketAddress ServerSocket Socket]
           [java.nio.channels FileChannel]
           [java.nio.file OpenOption StandardOpenOption]
           [java.util ArrayDeque Base64]))

(defn- read-until [^BufferedReader input part]
  (loop []
    (let [line (.readLine input)]
      (cond (nil? line) (throw (ex-info "Unexpected IRC EOF" {}))
            (str/includes? line part) (last (str/split line #" "))
            :else (recur)))))

(defn- ping [c]
  (client/send-command! c "PING" "bench")
  (loop []
    (let [m (client/receive! c 5000)]
      (cond (nil? m) (throw (ex-info "No PONG" {}))
            (= "PONG" (:command m)) (msg/trailing m)
            :else (recur)))))

(defn- clients []
  (let [s (server/start! {:port 0})
        c (client/start! {:port (:port s) :nick "local" :disable-default-caps? true})]
    (try
      (client/await-ready! c 5000)
      (with-open [socket (doto (Socket. "127.0.0.1" (int (:port s)))
                           (.setSoTimeout 5000) (.setTcpNoDelay true))]
        (let [input (BufferedReader. (InputStreamReader. (.getInputStream socket) "UTF-8"))
              output (OutputStreamWriter. (.getOutputStream socket) "UTF-8")]
          (.write output "NICK native\r\nUSER native 0 * :native\r\n")
          (.flush output)
          (read-until input " 001 ")
          (compare! 40 "IRC PING round trip over established loopback TCP" "JDK Socket"
                    #(ping c)
                    #(do (.write output "PING bench\r\n") (.flush output)
                         (read-until input " PONG ")))))
      (finally (client/close! c) (server/stop! s)))))

(defn- read-state [dir]
  (let [path (io/file dir "state.edn")
        lock (.toPath (io/file dir "state.edn.lock"))
        key ["user" "test"]
        config {:users {"user" {:networks {"test" {}}}} :history-limit 50 :state-file (str path)}
        cursors (into {} (map #(vector (str "device" %) %) (range 16)))]
    (spit path (pr-str {:version 1 :sessions {key {:nick "bench" :channels ["#test"]
                                                   :position 25 :messages [] :cursors cursors}}}))
    (compare! 45 "Lock and load 16 bouncer cursors from an EDN file" "JDK FileChannel + clojure.edn"
              #(let [store (bouncer-state/open! config)]
                 (try (get-in @(:initial store) [key :cursors])
                      (finally (bouncer-state/close! store))))
              #(with-open [channel (FileChannel/open lock (into-array OpenOption [StandardOpenOption/CREATE
                                                                                  StandardOpenOption/WRITE]))
                           _file-lock (.lock channel)]
                 (get-in (edn/read-string (slurp path)) [:sessions key :cursors])))))

(defn run! []
  (let [message ":nick!user@host PRIVMSG #chat :hello room"
        bytes (.getBytes (str message "\r\n") "UTF-8")]
    (compare! 38 "Parse prefixed PRIVMSG into prefix, command and parameters" "Clojure regex"
              #(msg/parse message)
              #(let [[_ nick user host cmd target text] (re-matches #":([^!]+)!([^@]+)@([^ ]+) ([A-Z]+) ([^ ]+) :(.+)" message)]
                 {:prefix {:nick nick :user user :host host} :command cmd :params [target text]}))
    (compare! 39 "Read one UTF-8 CRLF frame from a byte stream" "JDK BufferedReader"
              #(transport/read-line! (ByteArrayInputStream. bytes))
              #(.readLine (BufferedReader. (InputStreamReader. (ByteArrayInputStream. bytes) "UTF-8") 512))))
  (when (selected? 40) (clients))
  (let [opts {:mechanism "PLAIN" :username "example" :password "fixture"}
        empty-challenge (byte-array 0)]
    (compare! 41 "Frame a short SASL PLAIN response in Base64" "JDK Base64"
              #(sasl/chunks (sasl/next! (sasl/mechanism opts) empty-challenge))
              #(let [body (str (char 0) (:username opts) (char 0) (:password opts))]
                 [(.encodeToString (Base64/getEncoder) (.getBytes body "UTF-8"))])))
  (let [clients (into (sorted-map) (for [n (range 128)] [n {:nick (str "Member" n)}]))
        state (router/initial-state {:clients clients})
        query "MEMBER127"]
    (compare! 42 "Resolve final ASCII nick among 128 reservations" "Clojure some + JDK equalsIgnoreCase"
              #(router/nick-id state query)
              #(some (fn [[id c]] (when (.equalsIgnoreCase ^String (:nick c) query) id)) clients)))
  (compare! 43 "Bind and stop an idle loopback TCP listener" "JDK ServerSocket"
            #(let [s (server/start! {:port 0})]
               (try (pos? (:port s)) (finally (server/stop! s))))
            #(with-open [s (ServerSocket.)]
               (.bind s (InetSocketAddress. "127.0.0.1" 0))
               (pos? (.getLocalPort s))))
  (let [items (vec (range 96))]
    (compare! 44 "Append 96 items to a bounded 64-item history and snapshot" "JDK synchronised ArrayDeque"
              #(let [ring (history/ring 64)]
                 (doseq [x items] (history/push! ring x))
                 (history/snapshot ring))
              #(let [q (ArrayDeque. 64)]
                 (doseq [x items]
                   (locking q (when (= 64 (.size q)) (.removeFirst q)) (.addLast q x)))
                 (locking q (vec q)))))
  (when (selected? 45) (files/temporary-directory read-state))
  (let [s "RESUME filename.txt 4567 8192"]
    (compare! 46 "Decode a four-field DCC RESUME with an unquoted name" "clojure.string/split"
              #(dcc/parse-resume s)
              #(let [[cmd file port offset] (str/split s #" ")]
                 {:command cmd :filename file :port (parse-long port)
                  :offset (parse-long offset) :token nil})))
  (let [s "#123 42x [8192B] filename.txt"]
    (compare! 47 "Parse XDCC pack listing with integer byte size" "Clojure regex"
              #(xdcc/parse-list-notice s)
              #(let [[_ n gets bytes file] (re-matches #"#(\d+) (\d+)x \[(\d+)B\] (.+)" s)]
                 {:number (parse-long n) :gets (parse-long gets)
                  :size (parse-long bytes) :filename file})))
  (let [text (pr-str {:client {:host "localhost" :port 6697 :tls-enabled true :channels ["#test"]}})]
    (compare! 48 "Read one IRC client EDN configuration" "clojure.edn/read-string"
              #(config/parse text :edn) #(edn/read-string text))))

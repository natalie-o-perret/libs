(ns clojure-libs.protocols.irc.message
  (:refer-clojure :exclude [format])
  (:require [clojure.string :as str])
  (:import [java.nio CharBuffer]
           [java.nio.charset StandardCharsets]
           [java.util Locale]))

(defn utf8-size [^String s]
  ;; ASCII characters occupy one byte each. Keep strict surrogate validation
  ;; in the UTF-8 encoder for any input outside that range.
  (loop [i 0]
    (cond (= i (.length s)) i
          (< (int (.charAt s i)) 128) (recur (inc i))
          :else (.remaining (.encode (.newEncoder StandardCharsets/UTF_8) (CharBuffer/wrap s))))))
(defn invalid! [reason] (throw (ex-info reason {:type ::invalid-message})))
(defn upper-case [s] (.toUpperCase ^String s Locale/ROOT))
(defn lower-case [s] (.toLowerCase ^String s Locale/ROOT))
(def ^:private case-mapping
  (merge (zipmap "ABCDEFGHIJKLMNOPQRSTUVWXYZ" "abcdefghijklmnopqrstuvwxyz")
         {\[ \{ \] \} \\ \| \^ \~}))

(defn casefold [s] (str/escape s case-mapping))

(defn same-name?
  "Compare IRC identifiers using RFC 1459 folding, without allocating folded strings."
  [^String a ^String b]
  (and (= (.length a) (.length b))
       (loop [i 0]
         (if (= i (.length a))
           true
           (let [x (.charAt a i) y (.charAt b i)]
             (and (or (= x y) (= (get case-mapping x x) (get case-mapping y y)))
                  (recur (inc i))))))))

(defn valid-nick? [s]
  (boolean (and (string? s) (re-matches #"[A-Za-z\[\]\\`_^{|}][A-Za-z0-9\[\]\\`_^{|}-]{0,29}" s))))

(defn valid-user? [s]
  (boolean (and (string? s)
                (re-matches #"(?:[A-Za-z0-9._-]{1,16}|device-[A-Za-z0-9_-]{1,32})" s))))

(defn valid-channel? [s]
  (boolean (and (string? s) (<= (utf8-size s) 64)
                (re-matches #"[#&][^\x00\x07\r\n ,:]+" s))))

(defn- strip-ending [s]
  (cond (str/ends-with? s "\r\n") (subs s 0 (- (count s) 2))
        (str/ends-with? s "\n") (subs s 0 (dec (count s)))
        :else s))

(defn input-too-long? [raw]
  (let [raw (strip-ending raw)]
    (if (str/starts-with? raw "@")
      (let [space (.indexOf ^String raw " ")]
        (if (neg? space)
          (> (utf8-size (subs raw 1)) 4094)
          (or (> (utf8-size (subs raw 1 space)) 4094)
              (> (utf8-size (subs raw (inc space))) 510))))
      (> (utf8-size raw) 510))))

(defn unescape-tag [s]
  (str/replace s #"\\(.)|\\$"
               (fn [[_ ch]] (get {":" ";" "s" " " "r" "\r" "n" "\n"} ch (or ch "")))))

(defn escape-tag [s]
  (str/escape s {\\ "\\\\" \; "\\:" \space "\\s" \return "\\r" \newline "\\n"}))

(defn- valid-tag? [s]
  (boolean (re-matches #"\+?(?:[A-Za-z0-9.-]+/)?[A-Za-z0-9-]+" s)))

(defn parse-prefix [s]
  (when (or (not (string? s)) (empty? s) (re-find #"[\x00\r\n ]" s)) (invalid! "Invalid prefix"))
  (let [[_ nick user host] (re-matches #"([^!@:]+)(?:!([^@:]*))?(?:@(.+))?" s)]
    (when-not nick (invalid! "Invalid prefix"))
    (cond-> {:nick nick} (some? user) (assoc :user user) host (assoc :host host))))

(defn format-prefix [{:keys [nick user host]}]
  (let [s (str nick (when (some? user) (str "!" user)) (when host (str "@" host)))]
    (when-not (= (cond-> {:nick nick} (some? user) (assoc :user user) host (assoc :host host)) (parse-prefix s))
      (invalid! "Invalid prefix components"))
    s))

(defn- split-field [^String text]
  (let [space (.indexOf text " ")]
    (if (neg? space) [text nil]
        (loop [end (inc space)]
          (if (and (< end (.length text)) (= 32 (int (.charAt text end))))
            (recur (inc end))
            [(subs text 0 space) (subs text end)])))))

(defn parse [raw]
  (when-not (string? raw) (invalid! "Expected an IRC string"))
  (let [raw (strip-ending raw)]
    (when (or (empty? raw) (re-find #"[\x00\r\n]" raw))
      (invalid! "Empty message or embedded line delimiter"))
    (when (input-too-long? raw) (invalid! "IRC byte limit exceeded"))
    (let [[tags raw]
          (if (str/starts-with? raw "@")
            (let [[tag-text rest] (split-field raw)]
              (when-not rest (invalid! "Missing command after tags"))
              [(into {} (for [tag (str/split (subs tag-text 1) #";" -1)
                              :let [[key value] (str/split tag #"=" 2)]]
                          (do (when-not (valid-tag? key) (invalid! "Invalid tag key"))
                              [key (unescape-tag (or value ""))]))) rest])
            [{} raw])
          [prefix raw]
          (if (str/starts-with? raw ":")
            (let [[prefix rest] (split-field raw)]
              (when-not rest (invalid! "Missing command after prefix"))
              [(parse-prefix (subs prefix 1)) rest])
            [nil raw])
          [command rest] (split-field raw)]
      (when-not (re-matches #"(?:[A-Za-z]+|[0-9]{3})" command)
        (invalid! "Invalid command"))
      (loop [rest rest params []]
        (when (> (count params) 15) (invalid! "More than 15 parameters"))
        (if (or (nil? rest) (empty? rest))
          (cond-> {:command (upper-case command) :params params}
            (seq tags) (assoc :tags tags) prefix (assoc :prefix prefix))
          (if (str/starts-with? rest ":")
            (recur nil (conj params (subs rest 1)))
            (let [[param remaining] (split-field rest)]
              (recur remaining (conj params param)))))))))

(defn format [{:keys [tags prefix command params]}]
  (when-not (and (string? command) (re-matches #"(?:[A-Za-z]+|[0-9]{3})" command))
    (invalid! "Invalid command"))
  (when (> (count params) 15) (invalid! "More than 15 parameters"))
  (doseq [[i p] (map-indexed vector params)]
    (when (or (not (string? p)) (re-find #"[\x00\r\n]" p)
              (and (< i (dec (count params)))
                   (or (empty? p) (str/starts-with? p ":") (str/includes? p " "))))
      (invalid! "Invalid parameter or line injection")))
  (doseq [[k v] tags]
    (when-not (and (string? k) (valid-tag? k) (string? v) (not (str/includes? v "\u0000")))
      (invalid! "Invalid tag")))
  (let [line (str (when (seq tags)
                    (str "@" (str/join ";" (for [[k v] (sort-by (fn [[k _]] [(str/starts-with? k "+") k]) tags)]
                                             (str k (when (seq v) (str "=" (escape-tag v)))))) " "))
                  (when prefix (str ":" (format-prefix prefix) " "))
                  (upper-case command)
                  (apply str (map-indexed
                              (fn [i p]
                                (str " " (when (and (= i (dec (count params)))
                                                    (or (empty? p) (str/starts-with? p ":") (str/includes? p " "))) ":") p))
                              params)))]
    (when (input-too-long? line) (invalid! "IRC byte limit exceeded"))
    line))

(defn param [message i] (get (:params message) i ""))
(defn trailing [message] (or (peek (:params message)) ""))
(defn message [command & params] {:command command :params (vec params)})

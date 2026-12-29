(ns clojure-libs.protocols.torrent.bencode
  (:refer-clojure :exclude [bytes key])
  (:import [java.io ByteArrayOutputStream InputStream OutputStream]
           [java.nio ByteBuffer]
           [java.nio.charset CodingErrorAction StandardCharsets]
           [java.util Arrays]))

(def max-size (* 64 1024 1024))
(def max-depth 64)

(defn fail [message] (throw (ex-info message {})))
(defn byte-string? [x] (bytes? x))
(defn bytes ^bytes [x]
  (cond (bytes? x) x
        (string? x) (.getBytes ^String x StandardCharsets/UTF_8)
        :else (fail "Expected a byte array or UTF-8 string")))

(defn text [x]
  (when-not (bytes? x) (fail "Expected a byte string"))
  (str (.decode (doto (.newDecoder StandardCharsets/UTF_8)
                  (.onMalformedInput CodingErrorAction/REPORT)
                  (.onUnmappableCharacter CodingErrorAction/REPORT))
                (ByteBuffer/wrap x))))

(defn- octets [^bytes data ^long start ^long end]
  ;; A short key fits in one vector node. Hand the freshly allocated array
  ;; to the vector, never a caller-owned buffer. Keep large keys incremental.
  (let [n (- end start)]
    (if (<= n 32)
      (let [out (object-array n)]
        (dotimes [i n] (aset out i (Long/valueOf (bit-and 255 (aget data (+ start i))))))
        (clojure.lang.PersistentVector/adopt out))
      (loop [i start out (transient [])]
        (if (= i end)
          (persistent! out)
          (recur (inc i) (conj! out (bit-and 255 (aget data i)))))))))

(defn key
  "Dictionary keys are immutable vectors of unsigned octets, not decoded text."
  [x]
  (if (and (vector? x) (every? #(and (integer? %) (<= 0 % 255)) x))
    x
    (let [data (bytes x)] (octets data 0 (alength data)))))

(defn lookup [dictionary name] (get dictionary (key name)))

(defn compare-keys [a b]
  (loop [i 0]
    (cond (= i (min (count a) (count b))) (compare (count a) (count b))
          (= (nth a i) (nth b i)) (recur (inc i))
          :else (compare (nth a i) (nth b i)))))

(defn read-bounded ^bytes [source limit]
  (when-not (and (integer? limit) (<= 0 limit Integer/MAX_VALUE)) (fail "Invalid bencode size limit"))
  (if (instance? InputStream source)
    (let [out (ByteArrayOutputStream.)
          buffer (byte-array 8192)]
      (loop [total 0]
        (let [n (.read ^InputStream source buffer 0 (int (min 8192 (inc (- limit total)))))]
          (cond (neg? n) (.toByteArray out)
                (> (+ total n) limit) (fail "Bencoded input exceeds size limit")
                :else (do (.write out buffer 0 n) (recur (+ total n)))))))
    (let [data (bytes source)]
      (when (> (alength data) limit) (fail "Bencoded input exceeds size limit"))
      data)))

(defn- decode-input [source limit record-spans?]
  (let [data (read-bounded source limit)
        size (alength data)
        position (volatile! 0)
        spans (when record-spans? (volatile! {}))]
    (letfn [(peek-byte []
              (when (>= @position size) (fail "Truncated bencode"))
              (bit-and 255 (aget data @position)))
            (take-byte [] (let [b (peek-byte)] (vswap! position inc) b))
            (integer-value []
              (let [start (long @position)
                    end (loop [i start]
                          (cond
                            (>= i size) (fail "Truncated bencode")
                            (= (aget data i) 101) i
                            (> (- i start) 20) (fail "Bencode number too long")
                            :else (recur (inc i))))
                    s (String. data (int start) (int (- end start)) StandardCharsets/US_ASCII)]
                (vreset! position (inc end))
                (let [n (try (Long/parseLong s)
                             (catch NumberFormatException _ (fail "Invalid bencode int64")))]
                  (when-not (= s (Long/toString n)) (fail "Noncanonical bencode number"))
                  n)))
            (string-value [key?]
               ;; Scan canonical lengths directly from the byte array. A valid
               ;; prefix cannot exceed the document size, so n stays bounded
               ;; by a JVM array length before each multiplication.
              (let [start (long @position)]
                (loop [i start n 0]
                  (when (>= i size) (fail "Truncated bencode"))
                  (let [c (long (aget data i))]
                    (cond
                      (and (= c 58) (> i start))
                      (let [end (+ (inc i) n)]
                        (when (> end size) (fail "Truncated bencode string"))
                        (vreset! position end)
                        (if key?
                          (octets data (inc i) end)
                          (Arrays/copyOfRange data (int (inc i)) (int end))))

                      (or (not (<= 48 c 57)) (and (> i start) (zero? n)))
                      (fail "Noncanonical bencode number")

                      :else
                      (let [length (+ (* 10 n) (- c 48))]
                        (when (> length size) (fail "Truncated bencode string"))
                        (recur (inc i) length)))))))
            (value [depth]
              (when (> depth max-depth) (fail "Bencode nesting exceeds 64 levels"))
              (case (long (peek-byte))
                105 (do (take-byte) (integer-value))
                108 (do (take-byte)
                        (loop [items []]
                          (if (= (peek-byte) 101)
                            (do (take-byte) items)
                            (recur (conj items (value (inc depth)))))))
                100 (do (take-byte)
                        (loop [dictionary {} previous nil]
                          (if (= (peek-byte) 101)
                            (do (take-byte) dictionary)
                            (let [k (string-value true)]
                              (when (and previous (not (neg? (compare-keys previous k))))
                                (fail "Dictionary keys must be unique and in unsigned byte order"))
                              (let [start @position
                                    v (value (inc depth))]
                                (when (and record-spans? (zero? depth))
                                  (vswap! spans assoc k [start @position]))
                                (recur (assoc dictionary k v) k))))))
                (if (<= 48 (peek-byte) 57)
                  (string-value false)
                  (fail "Invalid bencode prefix"))))]
      (let [decoded (value 0)]
        (when-not (= @position size) (fail "Trailing bencoded data"))
        (if record-spans? {:value decoded :data data :spans @spans} decoded)))))

(defn decode-document
  "Strictly decode one value and retain byte spans of top-level dictionary values."
  ([source] (decode-document source max-size))
  ([source limit] (decode-input source limit true)))

(defn decode [source] (decode-input source max-size false))

(defn encode
  "Encode integers, byte arrays, UTF-8 strings, sequential lists and dictionaries."
  (^bytes [v]
   (let [out (ByteArrayOutputStream.)]
     (encode out v)
     (.toByteArray out)))
  ([^OutputStream out v]
   (letfn [(ascii [s] (.write out (.getBytes ^String s StandardCharsets/US_ASCII)))
           (string-value [data]
             (ascii (str (alength ^bytes data) ":"))
             (.write out ^bytes data))
           (value [v depth]
             (when (> depth max-depth) (fail "Bencode nesting exceeds 64 levels"))
             (cond
               (integer? v)
               (do (when-not (<= Long/MIN_VALUE v Long/MAX_VALUE)
                     (fail "Bencode integer exceeds int64"))
                   (ascii (str "i" v "e")))
               (or (bytes? v) (string? v)) (string-value (bytes v))
               (map? v)
               (let [entries (sort #(compare-keys (first %1) (first %2))
                                   (map (fn [[k item]] [(key k) item]) v))]
                 (when (some (fn [[[a] [b]]] (= a b)) (partition 2 1 entries))
                   (fail "Duplicate encoded dictionary key"))
                 (ascii "d")
                 (doseq [[k item] entries]
                   (string-value (byte-array (map unchecked-byte k)))
                   (value item (inc depth)))
                 (ascii "e"))
               (sequential? v)
               (do (ascii "l") (doseq [item v] (value item (inc depth))) (ascii "e"))
               :else (fail "Unsupported bencode type")))]
     (value v 0))))

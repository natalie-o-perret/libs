(ns clojure-libs.sql.scan
  "Explicit JDBC column bindings. Unknown columns and missing bindings are ignored."
  (:import [java.sql ResultSet]))

(defn column
  "Bind an exact SQL column label to a map key, optionally converting its JDBC value."
  ([label key] (column label key identity))
  ([label key decode]
   {:label label :key key :decode decode}))

(defn mapper
  "Build reusable bindings. The last binding for a label wins."
  [& columns]
  (into {} (map (juxt :label identity)) columns))

(defn- compile-columns [bindings ^ResultSet rows]
  (let [metadata (.getMetaData rows)
        n (.getColumnCount metadata)
        readers (object-array n)]
    (loop [index 1 keys []]
      (if (> index n) [keys readers]
          (if-let [binding (get bindings (.getColumnLabel metadata index))]
            (let [decode (:decode binding)]
              (aset readers (count keys) (fn [] (decode (.getObject rows (int index)))))
              (recur (inc index) (conj keys (:key binding))))
            (recur (inc index) keys))))))

(defn row-reader
  "Compile bindings against a result set. Return a zero-argument reader of its current row."
  [bindings ^ResultSet rows]
  (let [[keys ^objects readers] (compile-columns bindings rows)
        n (count keys)]
    (if (and (<= n 8) (= n (count (set keys))))
      ;; Small rows with unique keys fit a persistent array map. Prepare the
      ;; alternating keys once, then fill a private copy for every row.
      (let [template (object-array (* 2 n))]
        (dotimes [i n] (aset template (* i 2) (nth keys i)))
        (fn []
          (let [entries (aclone template)]
            (dotimes [i n] (aset entries (inc (* i 2)) ((aget readers i))))
            (clojure.lang.PersistentArrayMap. entries))))
      ;; Wide rows can promote to hash maps. Duplicate keys must still
      ;; decode each column in result-set order, keeping the final value.
      (fn []
        (loop [i 0 row {}]
          (if (= i n) row
              (recur (inc i) (assoc row (nth keys i) ((aget readers i))))))))))

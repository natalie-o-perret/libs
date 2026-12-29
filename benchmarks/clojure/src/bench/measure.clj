(ns bench.measure
  (:require [clojure.string :as str]))

(def ^:dynamic *selected* #{})
(def ^:private sink (volatile! nil))

(defn selected? [id] (*selected* id))

(defn- batch [f n]
  (let [t (System/nanoTime)]
    (dotimes [_ n] (vreset! sink (f)))
    (/ (double (- (System/nanoTime) t)) n)))

(defn- iterations [ns-per-op]
  (long (max 3 (min 500000 (Math/ceil (/ 30000000.0 ns-per-op))))))

(defn- pair [a b i]
  (if (even? i) [(a) (b)] (let [y (b)] [(a) y])))

(defn- samples [xs]
  (str/join "," (map #(Math/round (double %)) xs)))

(defn compare!
  "Check matching outputs before calibration. A projection can inspect images,
  normalise native return types or check invariants on randomised results."
  ([id workload other a b] (compare! id workload other a b identity))
  ([id workload other a b project]
   (when (selected? id)
     (let [x (project (a)) y (project (b))]
       (when-not (= x y)
         (binding [*print-length* 5 *print-level* 4]
           (throw (ex-info (str "Unequal outputs for " id ": " (pr-str [x y])) {})))))
     ;; Calibrate both batch sizes independently so the quicker implementation
     ;; still gets a measurable interval. Hold them fixed during measurement.
     (let [[na nb] (reduce (fn [[na nb] i]
                             (mapv iterations (pair #(batch a na) #(batch b nb) i)))
                           [3 3] (range 12))
           runs (mapv #(pair (fn [] (batch a na)) (fn [] (batch b nb)) %) (range 8))]
       (println (str/join "\t" [(format "%02d" id) workload other
                                (samples (map first runs)) (samples (map second runs))]))
       (flush)))))

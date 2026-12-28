(ns bench.functional
  (:refer-clojure :exclude [run!])
  (:require [bench.measure :refer [compare!]]
            [clojure-libs.functionalish.option :as option]
            [clojure-libs.functionalish.pseq :as pseq]
            [clojure-libs.functionalish.result :as result]
            [clojure-libs.functionalish.seq :as sq]
            [clojure-libs.functionalish.taskseq :as task]
            [clojure-libs.functionalish.validation :as validation])
  (:import [java.time Duration]
           [java.util Optional]
           [java.util.function Function]))

(defn run! []
  (let [values (vec (range 128))
        plus-one (reify Function (apply [_ v] (inc v)))]
    (compare! 15 "Map and unwrap 128 present integers" "JDK Optional"
              #(mapv (fn [x] (option/unwrap (option/map (option/some x) inc))) values)
              #(mapv (fn [x] (.get (.map (Optional/of x) plus-one))) values))
    (compare! 16 "Stop at first invalid integer in 128 values" "Clojure reduced"
              #(result/unwrap-err
                (result/traverse (fn [x] (if (< x 100) (result/ok x) (result/err x))) values))
              #(reduce (fn [xs x] (if (< x 100) (conj xs x) (reduced x))) [] values))
    (compare! 17 "Collect 28 validation errors in input order" "Clojure reduce"
              #(validation/unwrap-errors
                (validation/traverse (fn [x] (if (< x 100) (validation/success x) (validation/failure x))) values))
              #(second (reduce (fn [[ok err] x]
                                 (if (< x 100) [(conj ok x) err] [ok (conj err x)]))
                               [[] []] values))))
  (let [items (vec (range 1024))
        target? (fn [x] (= 999 x))
        source (-> (task/from-seq items)
                   (task/filter-async (fn [_ x] (even? x)))
                   (task/map-async (fn [_ x] (inc x)))
                   (task/take 128))
        xf (comp (filter even?) (map inc) (take 128))]
    (compare! 18 "Linear search for a match at index 999" "Clojure some"
              #(option/unwrap (sq/try-find target? items))
              #(some (fn [x] (when (target? x) x)) items))
    (compare! 19 "Filter, map and realise 128 values" "Clojure transducers"
              #(:values (task/to-vector source))
              #(into [] xf items))
    (let [work (fn [x] (Long/bitCount (long x)))
          fn-object (reify Function (apply [_ x] (work x)))]
      (compare! 20 "Parallel bit counts over 1024 integers in order" "JDK parallelStream"
                #(pseq/map work items {:workers 2})
                #(vec (.toList (.map (.parallelStream ^java.util.Collection items) fn-object)))))
    (let [timeout (Duration/ofHours 1)
          token (task/cancellation-token timeout)
          started (System/nanoTime)
          nanos (.toNanos timeout)]
      (compare! 21 "Check a live monotonic deadline at each of 1024 additions" "JDK nanoTime"
                #(reduce (fn [total x] (task/check-cancelled! token) (+ total x)) 0 items)
                #(reduce (fn [total x]
                           (when (>= (unchecked-subtract (System/nanoTime) started) nanos)
                             (throw (java.util.concurrent.TimeoutException.)))
                           (+ total x)) 0 items)))))

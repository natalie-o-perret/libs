(ns clojure-libs.functionalish.validation
  "Applicative validation. mapn, apply, sequence and traverse accumulate errors in order."
  (:refer-clojure :exclude [map apply sequence])
  (:require [clojure-libs.functionalish.option :as option]
            [clojure-libs.functionalish.result :as result]))

(defrecord Validation [success? value errors])

(defn success [value] (->Validation true value []))

(defn failure
  ([] (throw (IllegalArgumentException. "validation: failure requires at least one error")))
  ([error] (->Validation false nil [error]))
  ([error other & more] (->Validation false nil (into [error other] more))))

(defn success? [v] (true? (:success? v)))
(defn failure? [v] (false? (:success? v)))

(defn unwrap [v]
  (if (success? v) (:value v)
      (throw (ex-info "validation: unwrap called on Failure" {:errors (:errors v)}))))

(defn unwrap-errors [v]
  (if (failure? v) (:errors v)
      (throw (ex-info "validation: unwrap-errors called on Success" {:validation v}))))

(defn unwrap-or [v default] (if (success? v) (:value v) default))
(defn unwrap-or-else [v f] (if (success? v) (:value v) (f (:errors v))))
(defn map [v f] (if (success? v) (success (f (:value v))) v))
(defn map-error [v f] (if (failure? v) (assoc v :errors (mapv f (:errors v))) v))
(defn bind [v f] (if (success? v) (f (:value v)) v))

(defn traverse [f items]
  ;; Continue evaluating after a failure, but stop retaining success values.
  (let [errors (volatile! (transient []))
        values (reduce (fn [values item]
                         (let [v (f item)]
                           (if (success? v)
                             (if (zero? (count @errors)) (conj! values (:value v)) values)
                             (do (vreset! errors (reduce conj! @errors (:errors v))) values))))
                       (transient []) items)
        failures (persistent! @errors)]
    (if (seq failures) (->Validation false nil failures) (success (persistent! values)))))

(defn sequence [validations] (traverse identity validations))

(defn mapn
  "Combine any number of validations. Replaces upstream Map2 through Map5."
  [f & validations]
  (map (sequence validations) #(clojure.core/apply f %)))

(defn apply [v-fn v-value] (mapn (fn [f value] (f value)) v-fn v-value))
(defn from-result [r] (if (result/ok? r) (success (result/unwrap r)) (failure (result/unwrap-err r))))
(defn from-option [o error] (if (option/some? o) (success (option/unwrap o)) (failure error)))
(defn to-result [v] (if (success? v) (result/ok (:value v)) (result/err (:errors v))))
(defn to-option [v] (if (success? v) (option/some (:value v)) (option/none)))

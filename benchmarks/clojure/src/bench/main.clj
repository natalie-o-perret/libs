(ns bench.main
  (:require [bench.measure :as m]))

(def groups
  [['bench.data 1 9] ['bench.functional 15 21] ['bench.sql 22 25]
   ['bench.api 26 31] ['bench.ftp 32 37] ['bench.irc 38 48]
   ['bench.sftp 49 53] ['bench.torrent 54 61]])

(defn -main [& args]
  (let [ids (set (mapcat (fn [[_ first last]] (range first (inc last))) groups))
        selected (if (seq args) (set (map parse-long args)) ids)]
    (when-not (every? ids selected)
      (throw (ex-info "Unknown benchmark ID" {:ids args})))
    (try
      (binding [m/*selected* selected]
        (doseq [[group first last] groups :when (some selected (range first (inc last)))]
          ((requiring-resolve (symbol (str group) "run!")))))
      (finally (shutdown-agents)))))

(ns bench.files
  (:require [clojure.java.io :as io])
  (:import [java.nio.file Files]
           [java.nio.file.attribute FileAttribute]))

(defn temporary-directory [f]
  (let [root (.toFile (Files/createTempDirectory "libs-bench" (make-array FileAttribute 0)))]
    (try (f root)
         (finally
           (doseq [file (reverse (file-seq root))]
             (io/delete-file file))))))

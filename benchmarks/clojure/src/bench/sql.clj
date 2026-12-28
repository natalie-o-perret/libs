(ns bench.sql
  (:refer-clojure :exclude [run!])
  (:require [bench.measure :refer [compare!]]
            [clojure-libs.sql.query :as sql]
            [clojure-libs.sql.scan :as scan])
  (:import [java.sql Connection DriverManager ResultSet]))

(def bindings (scan/mapper (scan/column "ID" :id) (scan/column "LABEL" :label)))
(def select-sql "SELECT id, label FROM items WHERE id >= ? ORDER BY id")

(defn- row [^ResultSet rows]
  {:id (.getObject rows 1) :label (.getObject rows 2)})

(defn- jdbc [^Connection db n]
  (with-open [stmt (.prepareStatement db ^String select-sql)]
    (.setObject stmt 1 1)
    (with-open [rows (.executeQuery stmt)]
      (loop [out []]
        (if (and (< (count out) n) (.next rows))
          (recur (conj out (row rows)))
          out)))))

(defn- commit! [^Connection db]
  (.setAutoCommit db false)
  (try (let [out (jdbc db 1)] (.commit db) out)
       (catch Exception e (.rollback db) (throw e))
       (finally (.setAutoCommit db true))))

(defn run! []
  (with-open [db (DriverManager/getConnection "jdbc:h2:mem:bench")
              stmt (.createStatement db)]
    (.execute stmt "CREATE TABLE items AS SELECT x AS id, 'name-' || x AS label FROM SYSTEM_RANGE(1,64)")
    (with-open [rows (.executeQuery stmt "SELECT id, label FROM items WHERE id=1")]
      (.next rows)
      (let [read-row (scan/row-reader bindings rows)]
        (compare! 22 "Map two columns of the current H2 row" "JDBC indexed getObject"
                  read-row #(row rows))))
    (let [request [select-sql 1]]
      (compare! 23 "Prepare and fetch 64 H2 rows into maps" "JDBC"
                #(sql/query-all db bindings request) #(jdbc db 64))
      (compare! 24 "Prepare and consume first 8 of 64 H2 rows" "JDBC"
                #(into [] (take 8) (sql/query db bindings request)) #(jdbc db 8))
      (compare! 25 "Commit a single read on a borrowed H2 connection" "JDBC"
                #(sql/with-transaction db (fn [c] (jdbc c 1))) #(commit! db)))))

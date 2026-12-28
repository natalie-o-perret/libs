(ns bench.data
  (:refer-clojure :exclude [run!])
  (:require [bench.measure :refer [compare!]]
            [clojure.data.json :as native-json]
            [clojure.string :as str]
            [clojure.walk :as walk]
            [clojure.xml :as native-xml]
            [clojure-libs.data :as data]
            [clojure-libs.data.anonymize :as anonymize]
            [clojure-libs.data.barcode :as barcode]
            [clojure-libs.data.json :as json]
            [clojure-libs.data.pretty :as pretty]
            [clojure-libs.data.toml :as toml]
            [clojure-libs.data.xml :as xml]
            [clojure-libs.data.yaml :as yaml])
  (:import [com.google.zxing BarcodeFormat MultiFormatWriter]
           [com.google.zxing.client.j2se MatrixToImageWriter]
           [java.awt.image BufferedImage]
           [java.io ByteArrayInputStream PushbackReader StringReader]
           [java.util UUID]
           [org.tomlj Toml]
           [org.yaml.snakeyaml LoaderOptions Yaml]
           [org.yaml.snakeyaml.constructor SafeConstructor]))

(defn- uuid-shape [original values]
  (let [ids (mapv #(UUID/fromString %) values)]
    (when-not (and (= 16 (count ids)) (= 8 (count (set ids)))
                   (= (take 8 ids) (drop 8 ids)) (not-any? (set original) values)
                   (every? #(= 4 (.version ^UUID %)) ids))
      (throw (ex-info "Invalid UUID remapping" {})))
    (mapv (zipmap (take 8 ids) (range)) ids)))

(defn run! []
  (let [records (mapv (fn [n] {"id" n "label" (str "item" n)}) (range 32))
        text (native-json/write-str records)
        stream (str/join "\n" (map native-json/write-str records))
        bump #(if (number? %) (inc %) %)]
    (compare! 1 "Increment numeric leaves in 32 records" "clojure.walk/postwalk"
              #(data/transform records (fn [_ x] (bump x)))
              #(walk/postwalk bump records))
    (compare! 2 "Decode 32 JSON records" "clojure.data.json"
              #(json/unmarshal text) #(native-json/read-str text))
    (compare! 3 "Decode 32 consecutive JSON objects from reader" "clojure.data.json"
              #(let [decode (json/new-decoder (StringReader. stream))]
                 (vec (repeatedly 32 decode)))
              #(let [r (PushbackReader. (StringReader. stream) 64)]
                 (vec (repeatedly 32 (fn [] (native-json/read r)))))))
  (let [s (apply str (for [n (range 12)] (str "key" n ": value" n "\n")))]
    (compare! 4 "Parse YAML with 12 string fields" "SnakeYAML SafeConstructor"
              #(yaml/unmarshal s)
              #(into {} (.load (Yaml. (SafeConstructor. (LoaderOptions.))) ^String s))))
  (let [s (apply str (for [n (range 12)] (str "key" n " = " n "\n")))]
    (compare! 5 "Parse TOML with 12 integer fields" "TomlJ"
              #(toml/unmarshal s) #(into {} (.toMap (Toml/parse ^String s)))))
  (let [xml-bytes (.getBytes (str "<root>" (apply str (for [x (range 16)] (str "<v>" x "</v>"))) "</root>") "UTF-8")
        values (fn [root] (mapv (comp first :content) (:content root)))]
    (compare! 6 "Parse XML and collect 16 child texts" "clojure.xml"
              #(values (first (:content (xml/unmarshal xml-bytes))))
              #(values (native-xml/parse (ByteArrayInputStream. xml-bytes)))))
  (let [ids (mapv (fn [_] (str (UUID/randomUUID))) (range 8))
        input (into ids ids)]
    (compare! 7 "Consistently remap 16 UUIDs (8 distinct)" "JDK UUID + Clojure map"
              #(anonymize/identifiers input)
              #(let [remap (zipmap (distinct input) (repeatedly (fn [] (str (UUID/randomUUID)))))]
                 (mapv remap input))
              (partial uuid-shape input)))
  (let [text "inventory-4124"]
    (compare! 8 "Encode one 96x96 QR image" "ZXing"
              #(barcode/encode text :qr-code 96 96)
              #(MatrixToImageWriter/toBufferedImage
                (.encode (MultiFormatWriter.) text BarcodeFormat/QR_CODE 96 96))
              (fn [^BufferedImage i] (vec (.getRGB i 0 0 96 96 nil 0 96)))))
  (let [keys ["user_agent" "created_at" "document_name" "time_zone"]]
    (compare! 9 "Render four snake_case column headings" "clojure.string"
              #(mapv pretty/title keys)
              #(mapv (fn [k] (str/join " " (map str/capitalize (str/split k #"_")))) keys))))

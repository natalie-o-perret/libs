(ns clojure-libs.data.media-test
  (:require [clojure.test :refer [deftest is]]
            [clojure-libs.data.json :as json]
            [clojure-libs.data.media :as media])
  (:import [java.nio.charset StandardCharsets]))

(defn- utf8 [^String s] (.getBytes s StandardCharsets/UTF_8))

(defn- probe-data [format-name streams]
  (utf8 (json/marshal {:format {:format_name format-name} :streams streams})))

(def ^:private cover {:index 0 :codec_type "video" :codec_name "mjpeg" :disposition {:attached_pic 1}})
(def ^:private music {:index 1 :codec_type "audio" :codec_name "flac" :sample_rate "48000" :channels 2})
(def ^:private video {:index 2 :codec_type "video" :codec_name "ffv1" :width 2 :height 1})

(deftest selects-real-video-and-first-audio
  (let [probe (probe-data "matroska,webm" [cover music video (assoc music :index 3 :channels 1)])]
    (with-redefs [media/capture
                  (fn [[tool & args] limit]
                    (is (some #{"-protocol_whitelist"} args))
                    (is (some #{"-format_whitelist"} args))
                    (case tool
                      "ffprobe" probe
                      "ffmpeg" (case (second (drop-while #(not= "-map" %) args))
                                 "0:2" (do (is (= 6 limit)) (byte-array [1 2 3 4 5 6]))
                                 "0:1" (do (is (= 192000 limit)) (byte-array [1 0 2 0])))))]
      (is (= {:kind "video" :video_codec "ffv1" :width 2 :height 1
              :audio_codec "flac" :sample_rate 48000 :channels 2}
             (media/info "deps.edn")))
      (is (= [1 2 3 4 5 6] (vec (media/frame "deps.edn"))))
      (is (= [1 0 2 0] (vec (media/audio "deps.edn")))))))

(deftest missing-stream-and-size-checks
  (with-redefs [media/capture (constantly (probe-data "mp3" [cover music]))]
    (is (= "audio" (:kind (media/info "deps.edn"))))
    (is (thrown? clojure.lang.ExceptionInfo (media/frame "deps.edn"))))
  (with-redefs [media/capture (constantly (probe-data "png_pipe" [(assoc video :codec_name "png")]))]
    (is (= "image" (:kind (media/info "deps.edn"))))
    (is (thrown? clojure.lang.ExceptionInfo (media/audio "deps.edn"))))
  (with-redefs [media/capture (constantly (probe-data "mov" [(assoc video :width Long/MAX_VALUE)]))]
    (is (thrown-with-msg? clojure.lang.ExceptionInfo #"128 MiB" (media/frame "deps.edn"))))
  (with-redefs [media/capture (constantly (probe-data "wav" [(assoc music :sample_rate "0")]))]
    (is (thrown? clojure.lang.ExceptionInfo (media/info "deps.edn"))))
  (is (thrown? clojure.lang.ExceptionInfo (media/info "."))))

(deftest archive-ordinals-and-empty-files
  (with-redefs [media/capture
                (fn [[tool action _ index] _limit]
                  (is (= "libs-archive" tool))
                  (case action
                    "entries" (utf8 "3\tphotos/a b\n0\tphotos/a b\n")
                    "read" (do (is (= "1" index)) (byte-array 0))))]
    (is (= [{:path "photos/a b" :size 3} {:path "photos/a b" :size 0}]
           (media/entries "deps.edn")))
    (is (zero? (alength (media/read "deps.edn" 1))))
    (is (thrown? clojure.lang.ExceptionInfo (media/read "deps.edn" -1))))
  (with-redefs [media/capture (constantly (utf8 "3\tbad\tname\n"))]
    (is (thrown? clojure.lang.ExceptionInfo (media/entries "deps.edn")))))

(ns clojure-libs.data.media
  "Local media decoding and read-only archive access."
  (:gen-class)
  (:refer-clojure :exclude [read])
  (:require [clojure.string :as str]
            [clojure-libs.data.internal :as internal]
            [clojure-libs.data.json :as json])
  (:import [java.lang ProcessBuilder$Redirect]
           [java.nio.charset StandardCharsets]
           [java.nio.file Files LinkOption Path]
           [java.util.concurrent Callable FutureTask TimeUnit]))

(def ^:private mib (* 1024 1024))

(defn- local-file [path]
  (let [options (make-array LinkOption 0)
        file (.toRealPath (Path/of (str path) (make-array String 0)) options)]
    (when-not (Files/isRegularFile file options)
      (throw (ex-info "Expected a regular local file" {})))
    (str file)))

(defn- capture
  "Drain stdout concurrently so the child cannot block on a full pipe."
  ^bytes [args limit]
  (let [process (.start (doto (ProcessBuilder. ^java.util.List args)
                          (.redirectError ProcessBuilder$Redirect/DISCARD)))
        reader (FutureTask. ^Callable
                (fn []
                  (with-open [in (.getInputStream process)]
                    (.readNBytes in (int (inc limit))))))]
    (try
      (.close (.getOutputStream process))
      (doto (Thread. reader) (.setDaemon true) (.start))
      (when-not (.waitFor process 30 TimeUnit/SECONDS)
        (throw (ex-info "Media tool timed out" {:tool (first args)})))
      (let [^bytes result (.get reader 1 TimeUnit/SECONDS)]
        (when-not (zero? (.exitValue process))
          (throw (ex-info "Media tool failed" {:tool (first args) :exit (.exitValue process)})))
        (when (> (alength result) limit)
          (throw (ex-info "Output exceeds byte limit" {:limit limit})))
        result)
      (finally
        (when (.isAlive process) (.destroyForcibly process))
        (.cancel reader true)))))

(defn- input [file]
  ["-v" "error" "-threads" "1" "-protocol_whitelist" "file"
   "-format_whitelist" "png_pipe,jpeg_pipe,webp_pipe,wav,flac,mp3,ogg,mov,matroska,webm,avi"
   "-i" file])

(defn- first-stream [streams kind]
  (first (filter #(and (= kind (get % "codec_type"))
                       (or (= kind "audio") (zero? (get-in % ["disposition" "attached_pic"] 0))))
                 streams)))

(defn- positive [value]
  (let [n (parse-long (str value))]
    (when-not (and n (pos? n))
      (throw (ex-info "Invalid media dimensions or sample format" {})))
    n))

(defn- probe [file]
  (let [args (into ["ffprobe" "-of" "json" "-show_entries"
                    "stream=index,codec_type,codec_name,width,height,sample_rate,channels:stream_disposition=attached_pic:format=format_name"]
                   (input file))
        data (json/unmarshal (capture args mib))
        format-name (get-in data ["format" "format_name"])
        streams (get data "streams")
        video (first-stream streams "video")
        audio (first-stream streams "audio")]
    (when-not (and (or video audio) (not (str/blank? format-name)))
      (throw (ex-info "Missing image, video or audio stream" {})))
    (doseq [track (keep identity [video audio])]
      (when-not (and (nat-int? (get track "index")) (not (str/blank? (get track "codec_name"))))
        (throw (ex-info "Invalid stream descriptor" {}))))
    {:video (get video "index")
     :audio (get audio "index")
     :info {:kind (cond (nil? video) "audio" (str/ends-with? format-name "_pipe") "image" :else "video")
            :video_codec (get video "codec_name" "")
            :width (if video (positive (get video "width")) 0)
            :height (if video (positive (get video "height")) 0)
            :audio_codec (get audio "codec_name" "")
            :sample_rate (if audio (positive (get audio "sample_rate")) 0)
            :channels (if audio (positive (get audio "channels")) 0)}}))

(defn info
  "Return metadata for the first non-cover video and the first audio stream."
  [path]
  (:info (probe (local-file path))))

(defn- decode ^bytes [file index args limit]
  (when-not index (throw (ex-info "Missing requested stream" {})))
  (when (> limit (* 128 mib)) (throw (ex-info "Decoded media exceeds 128 MiB" {})))
  (let [command (into ["ffmpeg" "-hide_banner" "-nostdin" "-xerror" "-noautorotate"]
                      (concat (input file) ["-map" (str "0:" index) "-threads" "1"] args ["pipe:1"]))
        output (capture command limit)]
    (when (zero? (alength output)) (throw (ex-info "Empty decoded output" {})))
    output))

(defn frame
  "Return the first frame in coded orientation as packed RGB24 bytes."
  ^bytes [path]
  (let [file (local-file path)
        {:keys [info video]} (probe file)
        size (*' 3 (:width info) (:height info))
        output (decode file video ["-frames:v" "1" "-pix_fmt" "rgb24" "-f" "rawvideo"] size)]
    (when-not (= size (alength output)) (throw (ex-info "Incomplete frame" {})))
    output))

(defn audio
  "Return up to one second of interleaved PCM s16le at the source rate and channel count."
  ^bytes [path]
  (let [file (local-file path)
        {:keys [info audio]} (probe file)
        stride (*' 2 (:channels info))
        output (decode file audio ["-t" "1" "-c:a" "pcm_s16le" "-f" "s16le"] (*' stride (:sample_rate info)))]
    (when-not (zero? (mod (alength output) stride)) (throw (ex-info "Incomplete sample" {})))
    output))

(defn entries
  "List regular archive members in ordinal order as maps with :size and :path."
  [path]
  (let [listing (internal/text (capture ["libs-archive" "entries" (local-file path)] mib))]
    (mapv (fn [line]
            (let [[_ size name] (re-matches #"([0-9]+)\t([^\t\r\n]+)" line)
                  n (some-> size parse-long)]
              (when-not (and n (<= n (* 64 mib)))
                (throw (ex-info "Invalid archive entry" {})))
              {:size n :path name}))
          (if (empty? listing) [] (str/split-lines listing)))))

(defn read
  "Read one regular member by zero-based index, including empty members."
  ^bytes [path index]
  (when-not (nat-int? index) (throw (ex-info "Invalid archive index" {})))
  (capture ["libs-archive" "read" (local-file path) (str index)] (* 64 mib)))

(defn- text-bytes ^bytes [^String s] (.getBytes s StandardCharsets/UTF_8))

(defn- preview [op path]
  (when (and (= "1" (System/getenv "LIBS_PREVIEW")) (#{"frame" "audio" "info"} op))
    (let [data (capture ["libs-preview" op (local-file path)]
                        (if (= "info" op) mib (* 128 mib)))]
      (when (pos? (alength data)) data))))

(defn -main [& [command path index & extra]]
  (try
    (when (or (not path) extra (not= (= "read" command) (some? index)))
      (throw (ex-info "Usage: media (info|frame|audio|entries) PATH | media read PATH INDEX" {})))
    (let [^bytes output
          (or (preview command path)
              (case command
                "info" (text-bytes (str (json/marshal (info path)) "\n"))
                "frame" (frame path)
                "audio" (audio path)
                "entries" (text-bytes (apply str (for [{:keys [size path]} (entries path)] (str size "\t" path "\n"))))
                "read" (read path (when (re-matches #"[0-9]+" index) (parse-long index)))
                (throw (ex-info "Unknown media command" {}))))]
      (.write System/out output)
      (.flush System/out))
    (catch Exception e
      (binding [*out* *err*] (println (.getMessage e)))
      (System/exit 1))))

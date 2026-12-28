(ns bench.api
  (:refer-clojure :exclude [run!])
  (:require [bench.measure :refer [compare! selected?]]
            [clojure.data.json :as json]
            [clojure.java.io :as io]
            [clojure.string :as str]
            [clojure-libs.api-docs.cli :as cli]
            [clojure-libs.api-docs.openapi :as api]
            [clojure-libs.api-docs.ui :as ui]
            [clojure-libs.api-docs.ui.scalar :as scalar]
            [clojure-libs.api-docs.ui.swagger :as swagger])
  (:import [java.io InputStream]
           [java.nio.file CopyOption Files Path StandardCopyOption]
           [java.nio.file.attribute FileAttribute]))

(def routes
  {:info {:title "Items" :version "1.0"}
   :routes (mapv (fn [i] {:method :get :path (str "/items" i)
                          :summary (str "Read " i) :output {:type "string"}})
                 (range 8))})

;; A hand-written OpenAPI map for this fixed set of GET routes. Both paths
;; construct the paths and encode JSON for each invocation.
(defn- direct-openapi [{:keys [info routes]}]
  (json/write-str
   {:openapi "3.1.0" :info info
    :paths (into {} (for [{:keys [path summary output]} routes]
                      [path {:get {:summary summary
                                   :responses {"200" {:description "Success"
                                                      :content {"application/json" {:schema output}}}
                                               "default" {:description "Error"
                                                          :content {"application/json" {:schema api/error-schema}}}}}}]))}))

(defn- export [^Path destination]
  (let [temp (Files/createTempFile (.getParent destination) "spec" ".json" (make-array FileAttribute 0))]
    (try
      (spit (.toFile temp) (str (direct-openapi routes) "\n") :encoding "UTF-8")
      (Files/move temp destination (into-array CopyOption [StandardCopyOption/ATOMIC_MOVE
                                                           StandardCopyOption/REPLACE_EXISTING]))
      (.toFile destination)
      (finally (Files/deleteIfExists temp)))))

(defn- route [{:keys [request-method uri]}]
  (when (= :get request-method)
    (when-let [[_ id] (re-matches #"/items/([0-9]+)" uri)]
      {:status 200 :headers {"Content-Type" "application/json; charset=utf-8"}
       :body (json/write-str {:id (parse-long id)})})))

(defn- asset [id label handler uri resource]
  (when (selected? id)
    (let [serve (handler)
          request {:request-method :get :uri uri}
          url (io/resource (str "clojure_libs/api_docs/ui/" resource))]
      (compare! id label "JDK classpath URL stream"
                #(with-open [in ^InputStream (:body (serve request))] (.readAllBytes in))
                #(with-open [in (.openStream url)] (.readAllBytes in))
                #(java.nio.ByteBuffer/wrap %)))))

(defn run! []
  (compare! 26 "Build and serialise eight OpenAPI GET paths" "Clojure maps + data.json"
            #(api/openapi routes) #(direct-openapi routes) json/read-str)
  (let [router (api/router {:info (:info routes)
                            :routes [{:method :get :path "/items/{id}"
                                      :parameters [{:name "id" :in :path :schema {:type "integer"}}]
                                      :handler (fn [_ data] data)}]})
        request {:request-method :get :uri "/items/42" :headers {}}]
    (compare! 27 "Ring GET with one integer path parameter and JSON reply" "Clojure regex + data.json"
              #(router request) #(route request)))
  (when (selected? 28)
    (let [out (Files/createTempFile "openapi" ".json" (make-array FileAttribute 0))]
      (try
        (compare! 28 "Generate eight OpenAPI paths and atomically replace file" "data.json + JDK NIO"
                  #(cli/write-spec! routes (.toFile out)) #(export out)
                  #(json/read-str (slurp %)))
        (finally (Files/deleteIfExists out)))))
  (let [s "<h1 title=\"A & B\">Hello</h1>"]
    (compare! 29 "Escape a title containing HTML delimiters" "clojure.string/replace"
              #(ui/escape-html s)
              #(-> s (str/replace "&" "&amp;") (str/replace "<" "&lt;")
                   (str/replace ">" "&gt;") (str/replace "\"" "&quot;") (str/replace "'" "&#39;"))))
  (asset 30 "Read bundled Scalar JS via warm handler" scalar/handler "/scalar.js" "scalar/scalar.min.js")
  (asset 31 "Read bundled Swagger CSS via warm handler" swagger/handler "/swagger-ui.css" "swagger/swagger-ui.min.css"))

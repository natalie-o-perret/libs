(ns clojure-libs.protocols.irc.bouncer
  (:require [clojure.string :as str]
            [clojure-libs.protocols.irc.bouncer-state :as state]
            [clojure-libs.protocols.irc.client :as client]
            [clojure-libs.protocols.irc.history :as history]
            [clojure-libs.protocols.irc.message :as message]
            [clojure-libs.protocols.irc.mode :as mode]
            [clojure-libs.protocols.irc.router :as router]
            [clojure-libs.protocols.irc.sasl :as sasl]
            [clojure-libs.protocols.irc.server :as server]
            [clojure-libs.protocols.irc.transport :as transport])
  (:import [java.net Socket]
           [java.time Instant]))

(def capabilities #{"server-time" "message-tags" "echo-message" "multi-prefix" "batch" "draft/chathistory"
                    "away-notify" "extended-join" "setname" "cap-notify" "invite-notify"
                    "account-notify" "account-tag" "chghost"})

(def ^:private notification-caps
  {"AWAY" "away-notify" "ACCOUNT" "account-notify" "BATCH" "batch"
   "CHGHOST" "chghost" "SETNAME" "setname"})

(def ^:private member-prefixes {\q \~ \a \& \o \@ \h \% \v \+})

(defn- delivered! [runtime key device position]
  ;; The peer writer invokes this after flush, in queue order. A failed
  ;; socket write cannot move a device past undelivered replay or live chat.
  (locking (:lock runtime)
    (when-not @(:stopped? runtime)
      (let [cursor [key :cursors device]]
        (when (> position (get-in @(:sessions runtime) cursor))
          (swap! (:sessions runtime) assoc-in cursor position)
          (state/save! runtime))))))

(defn- send-down! [runtime id msg & [position]]
  (when-let [{:keys [peer caps nick device session-key]} (get @(:connections runtime) id)]
    (when (and (or (not= "TAGMSG" (:command msg)) (caps "message-tags"))
               (if-let [cap (get notification-caps (:command msg))] (caps cap) true)
               (or (not= "INVITE" (:command msg)) (caps "invite-notify")
                   (= (message/casefold (message/param msg 0)) (message/casefold (or nick "*")))))
      (try (let [msg (if (and (= "353" (:command msg)) (not (caps "multi-prefix")))
                       (update msg :params assoc 3 (str/replace (message/param msg 3) #"([@+%&~])[@+%&~]+" "$1")) msg)
                 msg (if (= "JOIN" (:command msg))
                       (assoc msg :params (if (caps "extended-join")
                                            [(message/param msg 0) (get (:params msg) 1 "*") (get (:params msg) 2 "")]
                                            [(message/param msg 0)])) msg)
                 rendered (router/render msg caps)]
             (if (and device position)
               (transport/send! peer rendered #(delivered! runtime session-key device position))
               (transport/send! peer rendered)))
           (catch Exception _ (transport/close-peer! peer))))))

(defn- server-msg [runtime command params]
  {:prefix {:nick (get-in runtime [:config :name] "bouncer.local")} :command command :params (vec params)})

(defn- numeric! [runtime id code & params]
  (send-down! runtime id (server-msg runtime code (into [(get-in @(:connections runtime) [id :nick] "*")] params))))

(defn- refuse! [runtime id reason]
  (send-down! runtime id (server-msg runtime "ERROR" [reason]))
  (transport/drain-close! (get-in @(:connections runtime) [id :peer]) 1000))

(defn- bare-nick [s] (str/replace s #"^[@+%&~]+" ""))
(defn- remove-name [names nick]
  (set (remove #(= (message/casefold (bare-nick %)) (message/casefold nick)) names)))

(defn- put-name [names nick] (conj (remove-name names (bare-nick nick)) nick))

(defn- track-channel [session msg]
  (let [command (:command msg) sender (get-in msg [:prefix :nick] "")
        own? (= (message/casefold sender) (message/casefold (:nick session)))
        target (message/param msg 0) key (message/casefold target)]
    (case command
      "JOIN" (if own?
               (-> session (assoc :prefix (:prefix msg))
                   (cond-> (= 3 (count (:params msg)))
                     (assoc :account (message/param msg 1) :realname (message/param msg 2)))
                   (assoc-in [:channels key] {:name target :topic "" :names #{sender}})
                   (assoc-in [:confirmed key] target)
                   (update-in [:desired key] assoc :name target))
               (if (contains? (:channels session) key)
                 (update-in session [:channels key :names] conj sender) session))
      "PART" (if own? (-> session (update :channels dissoc key) (update :confirmed dissoc key)
                          (update :desired dissoc key))
                 (if (contains? (:channels session) key)
                   (update-in session [:channels key :names] remove-name sender) session))
      "KICK" (if (= (message/casefold (message/param msg 1)) (message/casefold (:nick session)))
               (-> session (update :channels dissoc key) (update :confirmed dissoc key)
                   (update :desired dissoc key))
               (if (contains? (:channels session) key)
                 (update-in session [:channels key :names] remove-name (message/param msg 1)) session))
      "TOPIC" (if (contains? (:channels session) key)
                (assoc-in session [:channels key :topic] (message/param msg 1)) session)
      "332" (let [key (message/casefold (message/param msg 1))]
              (if (contains? (:channels session) key)
                (assoc-in session [:channels key :topic] (message/param msg 2)) session))
      "353" (let [key (message/casefold (message/param msg 2))]
              (if (contains? (:channels session) key)
                (update-in session [:channels key :names] #(reduce put-name % (str/split (message/trailing msg) #" +"))) session))
      "MODE" (if (contains? (:channels session) key)
               (reduce
                (fn [s {:keys [mode add? arg]}]
                  (if (and (contains? member-prefixes mode) arg)
                    (update-in s [:channels key :names]
                               (fn [names]
                                 (set (map (fn [name]
                                             (if (= (message/casefold (bare-nick name)) (message/casefold arg))
                                               (let [flags (set (subs name 0 (- (count name) (count (bare-nick name)))))
                                                     flags ((if add? conj disj) flags (get member-prefixes mode))]
                                                 (str (apply str (filter flags "~&@%+")) (bare-nick name))) name)) names)))) s))
                session (mode/parse (message/param msg 1) (drop 2 (:params msg)))) session)
      "QUIT" (update session :channels (fn [channels]
                                         (into {} (for [[key channel] channels]
                                                    [key (update channel :names remove-name sender)]))))
      "NICK" (let [nick (message/param msg 0)
                   session (cond-> session own? (-> (assoc :nick nick) (update :prefix assoc :nick nick)))]
               (update session :channels
                       (fn [channels]
                         (into {} (for [[key channel] channels]
                                    [key (update channel :names
                                                 (fn [names]
                                                   (set (map #(if (= (message/casefold (bare-nick %)) (message/casefold sender))
                                                                (str (subs % 0 (- (count %) (count (bare-nick %)))) nick) %) names))))])))))
      "ACCOUNT" (if own? (assoc session :account (message/param msg 0)) session)
      "SETNAME" (if own? (assoc session :realname (message/param msg 0)) session)
      "CHGHOST" (if own? (update session :prefix assoc :user (message/param msg 0) :host (message/param msg 1)) session)
      session)))

(defn- echo-match? [pending msg]
  (= (select-keys (:message pending) [:command :params]) (select-keys msg [:command :params])))

(defn- stamp-message [msg]
  (let [stamped (update msg :tags #(merge {"time" (str (Instant/now))} %))]
    (try (message/format stamped) stamped
         (catch clojure.lang.ExceptionInfo _ msg))))

(defn- upstream-message! [runtime session-key upstream msg]
  (locking (:lock runtime)
    (when (and (not @(:stopped? runtime)) (get @(:sessions runtime) session-key))
      (let [session (get @(:sessions runtime) session-key) command (:command msg)]
        (cond
          (= command "001")
          (do
            (when-not (= (:nick session) (message/param msg 0))
              (doseq [id (:downstreams session)]
                (send-down! runtime id {:prefix (or (:prefix session) {:nick (:nick session)})
                                        :command "NICK" :params [(message/param msg 0)]})
                (swap! (:connections runtime) assoc-in [id :nick] (message/param msg 0))))
            (swap! (:sessions runtime) update session-key assoc :nick (message/param msg 0) :channels {} :pending [] :initial-motd? true)
            (when-not (= (:nick session) (message/param msg 0)) (state/save! runtime))
            (doseq [{:keys [name key]} (vals (:desired session))]
              (apply client/send-command! upstream "JOIN" (cond-> [name] key (conj key)))))

          (and (:initial-motd? session) (#{"375" "372" "376" "422"} command))
          (when (#{"376" "422"} command)
            (swap! (:sessions runtime) assoc-in [session-key :initial-motd?] false))

          :else
          (when-not (#{"CAP" "AUTHENTICATE" "PING" "PONG" "002" "003" "004" "005"
                       "900" "903" "904" "905" "906" "907"} command)
            (let [old-nick (:nick session)
                  confirmed (:confirmed session)
                  session (track-channel session msg)
                  _ (when (or (> (count (:channels session)) (get-in runtime [:config :max-channels-per-network] 32))
                              (some #(> (count (:names %)) 4096) (vals (:channels session))))
                      (throw (ex-info "Upstream channel state exceeds bouncer limits" {})))
                  own? (= (message/casefold (get-in msg [:prefix :nick] "")) (message/casefold (:nick session)))
                  pending (when (and own? (#{"PRIVMSG" "NOTICE" "TAGMSG"} command))
                            (first (filter #(echo-match? % msg) (:pending session))))
                  session (if pending (update session :pending #(vec (remove (fn [p] (= (:id p) (:id pending))) %))) session)
                  chat? (#{"PRIVMSG" "NOTICE"} command)
                  msg (if chat? (stamp-message msg) msg)
                  session (cond-> session chat? (update :position inc))]
              (swap! (:sessions runtime) assoc session-key session)
              (when (and (= command "NICK")
                         (= (message/casefold old-nick) (message/casefold (get-in msg [:prefix :nick] ""))))
                (doseq [id (:downstreams session)]
                  (swap! (:connections runtime) assoc-in [id :nick] (:nick session))))
              (when chat?
                (let [target (message/param msg 0)
                      target (if (or own? (message/valid-channel? target)) target (get-in msg [:prefix :nick]))
                      time (try (Instant/parse (get-in msg [:tags "time"])) (catch Exception _ (Instant/now)))]
                  (history/push! (:history session) {:time time :target (message/casefold target) :message msg})))
              (when (or chat? (not= old-nick (:nick session)) (not= confirmed (:confirmed session)))
                (state/save! runtime))
              (doseq [id (:downstreams session)
                      :let [down (get @(:connections runtime) id)]
                      :when (or (not= id (:origin pending)) ((:caps down #{}) "echo-message"))]
                (send-down! runtime id msg (when chat? (:position session)))))))))))

(defn- ensure-upstream! [runtime user network]
  (let [key [user network]]
    (when-not (contains? @(:sessions runtime) key)
      (let [config (get-in runtime [:config :users user :networks network])
            store (:store runtime)
            saved (when store (get @(:initial store) key))
            nick (or (:nick saved) (:nick config "clojure"))
            confirmed (or (:confirmed saved) (into {} (map #(vector (message/casefold %) %) (:channels config))))
            desired (update-vals confirmed #(hash-map :name %))
            session {:nick nick :confirmed confirmed :position (:position saved 0) :cursors (:cursors saved {})
                     :realname (:realname config "Clojure IRC")
                     :account "*" :channels {} :desired desired :pending [] :initial-motd? true
                     :downstreams #{} :history (history/ring (get-in runtime [:config :history-limit] 500))}]
        (doseq [entry (:entries saved)] (history/push! (:history session) entry))
        (swap! (:sessions runtime) assoc key session)
        (when store (swap! (:initial store) dissoc key))
        (let [upstream (client/start! (-> config
                                          (dissoc :channels)
                                          (assoc :nick nick :auto-reconnect? true
                                                 :disable-default-caps? true
                                                 :requested-caps (vec (sort (disj capabilities "draft/chathistory")))
                                                 :on-message (fn [upstream msg]
                                                               (try (upstream-message! runtime key upstream msg)
                                                                    (catch Exception e
                                                                      (when-let [peer (:peer @(:state upstream))] (transport/close-peer! peer))
                                                                      (throw e)))))))]
          (swap! (:sessions runtime) assoc-in [key :client] upstream))))
    key))

(defn- replay! [runtime id session]
  (doseq [[_ {:keys [name topic names]}] (sort-by key (:channels session))]
    (send-down! runtime id {:prefix (or (:prefix session) {:nick (:nick session) :user "bouncer" :host "localhost"})
                            :command "JOIN" :params [name (:account session "*") (:realname session "")]})
    (when (seq topic) (numeric! runtime id "332" name topic))
    (doseq [chunk (partition-all 8 (sort names))]
      (numeric! runtime id "353" "=" name (str/join " " chunk)))
    (numeric! runtime id "366" name "End of NAMES"))
  (let [device (get-in @(:connections runtime) [id :device])
        position (:position session)
        unread (- position (get (:cursors session) device 0))
        n (min unread (get-in runtime [:config :replay-limit] 50))
        entries (vec (take-last n (history/snapshot (:history session))))
        begin (- position (count entries))]
    (doseq [[i entry] (map-indexed vector entries)]
      (send-down! runtime id (:message entry) (+ begin i 1)))))

(defn- register-device! [runtime key device]
  (let [{:keys [downstreams cursors]} (get @(:sessions runtime) key)]
    (cond
      (some #(= device (get-in @(:connections runtime) [% :device])) downstreams) false
      (contains? cursors device) true
      (>= (count cursors) state/device-limit) false
      :else (do (swap! (:sessions runtime) assoc-in [key :cursors device] 0)
                (state/save! runtime)
                true))))

(defn- register! [runtime id]
  (let [{:keys [nick user registered? cap? identity]} (get @(:connections runtime) id)]
    (when (and (not @(:stopped? runtime)) nick user (not registered?) (not cap?))
      (if-not identity
        (do (numeric! runtime id "464" "Bouncer authentication required") (refuse! runtime id "Authentication required"))
        (let [[account network] identity
              key (ensure-upstream! runtime account network)
              device (when (str/starts-with? user "device-") (subs user 7))]
          (if (and device (not (register-device! runtime key device)))
            (refuse! runtime id "Invalid, active or unavailable device")
            (let [session (get @(:sessions runtime) key)]
              (swap! (:connections runtime) update id assoc :registered? true :session-key key
                     :device device :nick (:nick session))
              (swap! (:sessions runtime) update-in [key :downstreams] conj id)
              (numeric! runtime id "001" (str "Connected to " network " through the bouncer"))
              (numeric! runtime id "376" "End of MOTD")
              (replay! runtime id session))))))))

(defn- authenticate! [runtime id value]
  (let [down (get @(:connections runtime) id)]
    (if (or (:registered? down)
            (not (or (get-in down [:peer :tls?]) (get-in runtime [:config :allow-insecure-auth?]))))
      (do (numeric! runtime id "464" "Authentication unavailable") (refuse! runtime id "Authentication unavailable"))
      (let [[identity password] (str/split value #":" 2)
            [account network extra] (str/split identity #"/" -1)
            account (message/lower-case account)
            user (get-in runtime [:config :users account])
            valid? (and password (nil? extra)
                        (sasl/password-matches? password (or (:password-hash user) (:dummy-password-hash runtime)))
                        (contains? (:networks user) network))]
        (if valid?
          (swap! (:connections runtime) assoc-in [id :identity] [account network])
          (do (numeric! runtime id "464" "Invalid bouncer credentials") (refuse! runtime id "Invalid bouncer credentials")))))))

(defn- cap! [runtime id msg]
  (let [down (get @(:connections runtime) id) target (:nick down "*")
        respond #(send-down! runtime id (server-msg runtime "CAP" [target %1 %2]))]
    (case (message/upper-case (message/param msg 0))
      "LS" (do (when-not (:registered? down) (swap! (:connections runtime) assoc-in [id :cap?] true))
               (let [version (max (:cap-version down 0)
                                  (try (Long/parseLong (message/param msg 1)) (catch NumberFormatException _ 0)))]
                 (swap! (:connections runtime) assoc-in [id :cap-version] version)
                 (when (>= version 302) (swap! (:connections runtime) update-in [id :caps] conj "cap-notify")))
               (respond "LS" (str/join " " (sort capabilities))))
      "LIST" (respond "LIST" (str/join " " (sort (:caps down))))
      "REQ" (let [requested (str/split (message/param msg 1) #" +")]
              (when-not (:registered? down) (swap! (:connections runtime) assoc-in [id :cap?] true))
              (if (every? #(capabilities (str/replace % #"^-" "")) requested)
                (do (doseq [cap requested
                            :when (not (and (= cap "-cap-notify") (>= (:cap-version down 0) 302)))]
                      (swap! (:connections runtime) update-in [id :caps]
                             (if (str/starts-with? cap "-") disj conj) (str/replace cap #"^-" "")))
                    (respond "ACK" (str/join " " requested)))
                (respond "NAK" (str/join " " requested))))
      "END" (swap! (:connections runtime) assoc-in [id :cap?] false)
      (numeric! runtime id "410" (message/param msg 0) "Invalid CAP subcommand"))))

(defn- forward! [runtime id msg]
  (let [down (get @(:connections runtime) id) key (:session-key down)
        session (get @(:sessions runtime) key) upstream (:client session)]
    (if-not (= :registered (:status @(:state upstream)))
      (numeric! runtime id "263" (:command msg) "Upstream offline, reconnecting")
      (try
        (let [msg (cond-> (dissoc msg :prefix :tags)
                    (and ((:caps down) "message-tags") (contains? (:caps @(:state upstream)) "message-tags"))
                    (assoc :tags (into {} (filter #(str/starts-with? (clojure.core/key %) "+") (:tags msg)))))]
          (when (#{"JOIN" "PART"} (:command msg))
            (let [leave-all? (and (= "JOIN" (:command msg)) (= "0" (message/param msg 0)))
                  channels (if leave-all? [] (str/split (message/param msg 0) #","))
                  keys (str/split (message/param msg 1) #"," -1)
                  _ (doseq [channel channels]
                      (when-not (message/valid-channel? channel) (throw (ex-info "Invalid channel" {}))))
                  desired (reduce (fn [m [index channel]]
                                    (if (= "JOIN" (:command msg))
                                      (assoc m (message/casefold channel)
                                             {:name channel :key (not-empty (nth keys index ""))})
                                      (dissoc m (message/casefold channel))))
                                  (if leave-all? {} (:desired session)) (map-indexed vector channels))]
              (when (> (count desired) (get-in runtime [:config :max-channels-per-network] 32))
                (throw (ex-info "Bouncer channel limit reached" {})))
              (swap! (:sessions runtime) assoc-in [key :desired] desired)))
          (when (#{"PRIVMSG" "NOTICE" "TAGMSG"} (:command msg))
            (swap! (:sessions runtime) update-in [key :pending]
                   #(vec (take-last 256 (conj % {:id (str (java.util.UUID/randomUUID)) :origin id :message msg})))))
          (client/send! upstream msg)
          (when (and (#{"PRIVMSG" "NOTICE" "TAGMSG"} (:command msg))
                     (not (contains? (:caps @(:state upstream)) "echo-message")))
            (upstream-message! runtime key upstream
                               (assoc msg :prefix {:nick (:nick session) :user "bouncer" :host "localhost"}))))
        (catch Exception _ (numeric! runtime id "263" (:command msg) "Cannot forward command"))))))

(defn- history-batch! [runtime id type target messages complete?]
  (let [batch (str "history-" (java.util.UUID/randomUUID))
        start (cond-> (server-msg runtime "BATCH" (cond-> [(str "+" batch) type] target (conj target)))
                complete? (assoc :tags {"draft/chathistory-end" ""}))
        messages (into [start] (concat (map #(assoc-in % [:tags "batch"] batch) messages)
                                       [(server-msg runtime "BATCH" [(str "-" batch)])]))
        caps (get-in @(:connections runtime) [id :caps])]
    (doseq [message messages] (message/format (router/render message caps)))
    (doseq [message messages] (send-down! runtime id message))))

(defn- history-targets [session first-selector second-selector limit]
  (let [times (mapv (fn [selector]
                      (when-not (str/starts-with? selector "timestamp=")
                        (throw (ex-info "TARGETS requires timestamps" {})))
                      (Instant/parse (subs selector 10))) [first-selector second-selector])
        [start end] (sort times)
        latest (reduce (fn [targets entry]
                         (let [target (:target entry) previous (get targets target)]
                           (if (or (nil? previous) (.isAfter ^Instant (:time entry) (:time previous)))
                             (assoc targets target entry) targets)))
                       {} (history/snapshot (:history session)))
        targets (filter (fn [[target entry]]
                          (and (or (not (message/valid-channel? target)) (contains? (:channels session) target))
                               (.isAfter ^Instant (:time entry) start) (.isBefore ^Instant (:time entry) end))) latest)
        targets (sort-by (fn [[target entry]] [(:time entry) target]) #(compare %2 %1) targets)]
    {:entries (take limit targets) :complete? (<= (count targets) limit)}))

(defn- chathistory! [runtime id msg]
  (let [down (get @(:connections runtime) id) session (get @(:sessions runtime) (:session-key down))
        [subcommand target & selectors] (:params msg) target (or target "*")
        key (message/casefold target)]
    (cond
      (not (and ((:caps down) "batch") ((:caps down) "draft/chathistory")))
      (numeric! runtime id "421" "CHATHISTORY" "Capability not enabled")
      (and (message/valid-channel? target) (not (contains? (:channels session) key)))
      (numeric! runtime id "442" target "Not on channel")
      :else
      (try
        (let [limit (Long/parseLong (or (last selectors) ""))
              _ (when-not (<= 1 limit 100) (throw (ex-info "History response limit is 1 to 100" {})))]
          (if (= "TARGETS" (message/upper-case (or subcommand "")))
            (let [_ (when-not (= 2 (count selectors)) (throw (ex-info "Invalid TARGETS parameters" {})))
                  selected (history-targets session target (first selectors) limit)
                  messages (mapv (fn [[name entry]] (server-msg runtime "CHATHISTORY" ["TARGETS" name (str (:time entry))]))
                                 (:entries selected))]
              (history-batch! runtime id "draft/chathistory-targets" nil messages (:complete? selected)))
            (let [entries (vec (filter #(= key (:target %)) (history/snapshot (:history session))))
                  selected (history/select-history entries subcommand (vec (butlast selectors)) limit)]
              (history-batch! runtime id "chathistory" target (mapv :message (:entries selected)) (:complete? selected)))))
        (catch Exception e
          (if (= ::message/invalid-message (:type (ex-data e)))
            (numeric! runtime id "417" "CHATHISTORY" "History response exceeds byte limit")
            (numeric! runtime id "461" "CHATHISTORY" "Invalid history request")))))))

(defn- downstream! [runtime peer]
  (let [id (:id peer) deadline (+ (System/nanoTime) (* 1000000 (get-in runtime [:config :registration-timeout-ms] 10000)))]
    (try
      (locking (:lock runtime)
        (swap! (:connections runtime) assoc id {:peer peer :caps #{} :cap? false :registered? false}))
      (loop []
        (let [registered? (get-in @(:connections runtime) [id :registered?])
              timeout (if registered? (get-in runtime [:config :read-timeout-ms] 180000)
                          (max 1 (quot (- deadline (System/nanoTime)) 1000000)))]
          (when (and (not registered?) (>= (System/nanoTime) deadline))
            (throw (ex-info "Bouncer registration deadline exceeded" {})))
          (.setSoTimeout ^Socket (:socket peer) (int timeout))
          (when-let [msg (transport/read-message! peer)]
            (when (:prefix msg) (throw (ex-info "Downstream supplied a prefix" {})))
            (locking (:lock runtime)
              (let [down (get @(:connections runtime) id)]
                (case (:command msg)
                  "CAP" (cap! runtime id msg)
                  "PASS" (authenticate! runtime id (message/param msg 0))
                  "USER" (let [user (message/param msg 0)]
                           (cond
                             (:registered? down) (numeric! runtime id "462" "Already registered")
                             (and (= 4 (count (:params msg)))
                                  (if (str/starts-with? user "device-")
                                    (state/device-id? (subs user 7))
                                    (re-matches #"[A-Za-z0-9._-]{1,16}" user)))
                             (swap! (:connections runtime) assoc-in [id :user] user)
                             :else (refuse! runtime id "Invalid USER")))
                  "NICK" (if-not (message/valid-nick? (message/param msg 0))
                           (numeric! runtime id "432" (message/param msg 0) "Invalid nickname")
                           (if (:registered? down) (forward! runtime id msg)
                               (swap! (:connections runtime) assoc-in [id :nick] (message/param msg 0))))
                  "PING" (send-down! runtime id (server-msg runtime "PONG" [(message/param msg 0)]))
                  "PONG" nil
                  "AUTHENTICATE" (numeric! runtime id "462" "Use the configured upstream credentials")
                  ;; Never wait for the remote TLS close_notify under the delivery lock.
                  ("QUIT" "DETACH") (transport/drain-close! peer 1000)
                  "CHATHISTORY" (if (:registered? down) (chathistory! runtime id msg) (numeric! runtime id "451" "Register first"))
                  (cond
                    (not (:registered? down)) (numeric! runtime id "451" "Register first")
                    :else (forward! runtime id msg)))
                (when-not (or @(:closed? peer) @(:draining? peer)) (register! runtime id))))
            (when-not (or @(:closed? peer) @(:draining? peer)) (recur)))))
      (catch Exception _)
      (finally
        (when-not @(:draining? peer) (transport/close-peer! peer))
        (locking (:lock runtime)
          (when-let [key (get-in @(:connections runtime) [id :session-key])]
            (swap! (:sessions runtime) update-in [key :downstreams] disj id))
          (swap! (:connections runtime) dissoc id))))))

(declare stop!)

(defn start! [options]
  (let [users (server/validate-accounts (:users options))
        _ (when (empty? users) (throw (ex-info "Bouncer needs users" {})))
        _ (when-not (or (:ssl-context options) (:allow-insecure-auth? options))
            (throw (ex-info "Bouncer authentication requires TLS or explicit :allow-insecure-auth?" {})))
        _ (doseq [[_ user] users]
            (when-not (and (<= 1 (count (:networks user)) 16)
                           (every? #(re-matches #"[A-Za-z0-9._-]{1,64}" %) (keys (:networks user))))
              (throw (ex-info "Each user needs named, privately owned networks" {})))
            (doseq [[_ network] (:networks user)]
              (client/validate-config network)
              (when-not (boolean? (:auto-connect? network false))
                (throw (ex-info "Network auto-connect? must be a boolean" {})))))
        options (merge {:name "bouncer.local" :history-limit 500 :replay-limit 50 :max-clients 128} options {:users users})
        _ (when-not (and (<= 1 (:history-limit options) 10000) (<= 0 (:replay-limit options) 100)
                         (<= 1 (:max-channels-per-network options 32) 256)
                         (re-matches #"[A-Za-z0-9.-]{1,64}" (:name options)))
            (throw (ex-info "Invalid bouncer limits or name" {})))
        _ (doseq [[_ user] users [_ network] (:networks user)]
            (when (> (count (:channels network)) (:max-channels-per-network options 32))
              (throw (ex-info "Configured bouncer channels exceed limit" {}))))
        hash (:password-hash (first (vals users)))
        runtime {:config options :users users :sessions (atom {}) :connections (atom {}) :stopped? (atom false)
                 :lock (Object.) :dummy-password-hash (sasl/password-hash (str (java.util.UUID/randomUUID))
                                                                          (Long/parseLong (subs hash 4 6)))}
        runtime (assoc runtime :store (state/open! options))
        listener (try (transport/listen! options #(downstream! runtime %))
                      (catch Throwable e (state/close! (:store runtime)) (throw e)))
        bouncer (merge listener runtime)]
    (try
      (locking (:lock runtime)
        (doseq [[user account] users [network config] (:networks account) :when (:auto-connect? config)]
          (ensure-upstream! runtime user network)))
      bouncer
      (catch Throwable error
        (try (stop! bouncer) (catch Throwable cleanup-error (.addSuppressed error cleanup-error)))
        (throw error)))))

(defn upstream [bouncer account network]
  (get-in @(:sessions bouncer) [[(message/lower-case account) network] :client]))

(defn stop! [bouncer]
  (let [clients (locking (:lock bouncer)
                  (reset! (:stopped? bouncer) true)
                  (mapv :client (vals @(:sessions bouncer))))]
    (try
      (transport/stop! bouncer)
      (doseq [upstream clients] (client/close! upstream))
      (when-not (transport/wait-empty! bouncer 5000) (throw (ex-info "Bouncer sessions did not stop" {})))
      :stopped
      (finally (state/close! (:store bouncer))))))

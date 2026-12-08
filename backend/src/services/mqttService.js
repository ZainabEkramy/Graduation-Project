const fs = require("fs");
const mqtt = require("mqtt");

const caPath =
  process.env.MQTT_CA_PATH ||
  "D:/GraduationProject/project/Certificate/ca.crt";

const caCert = fs.readFileSync(caPath);

const MQTT_BROKER_URL =
  process.env.MQTT_URL ||
  process.env.MQTT_BROKER_URL ||
  "mqtts://192.168.0.102:8883";

const VITALS_TOPIC = process.env.MQTT_VITALS_TOPIC || "hisn/patient/vitals";
const ECG_TOPIC = process.env.MQTT_ECG_TOPIC || "hisn/patient/data";
const STATUS_TOPIC = process.env.MQTT_STATUS_TOPIC || "hisn/device/status";

const mqttOptions = {
  ca: caCert,
  rejectUnauthorized: true,
  reconnectPeriod: 3000,
  connectTimeout: 10000,
};

const MAX_HISTORY = 60;
const VITALS_TIMEOUT_MS = 7000;
const CHECK_INTERVAL_MS = 2000;

let ecgHistory = [];
let deviceConnected = false;
let lastVitalsAt = 0;
let timeoutWatcher = null;

let latestVitals = {
  device_connected: false,
  heart_rate_bpm: 0,
  heart_rate_valid: false,
  spo2_percent: 0,
  spo2_valid: false,
  temperature_c: 0,
  temperature_valid: false,
  ecg: 0,
  ecg_source: "python_dataset",
  simulated_ecg: true,
  updated_at: null,
  last_vitals_at: null,
};

let client = null;

function pushEcgSample(val) {
  if (typeof val !== "number" || Number.isNaN(val)) return;
  ecgHistory = [...ecgHistory.slice(-(MAX_HISTORY - 1)), val];
}

function markDeviceOffline(nowIso = new Date().toISOString()) {
  if (deviceConnected || latestVitals.device_connected) {
    deviceConnected = false;
    latestVitals = {
      ...latestVitals,
      device_connected: false,
      updated_at: nowIso,
    };
  }
}

function markDeviceOnline(
  nowTimestamp = Date.now(),
  nowIso = new Date(nowTimestamp).toISOString()
) {
  lastVitalsAt = nowTimestamp;
  deviceConnected = true;
  latestVitals = {
    ...latestVitals,
    device_connected: true,
    last_vitals_at: nowIso,
    updated_at: nowIso,
  };
}

function startVitalsTimeoutWatcher() {
  if (timeoutWatcher) return;

  timeoutWatcher = setInterval(() => {
    if (deviceConnected && lastVitalsAt > 0) {
      const elapsed = Date.now() - lastVitalsAt;
      if (elapsed > VITALS_TIMEOUT_MS) {
        markDeviceOffline();
      }
    }
  }, CHECK_INTERVAL_MS);
}

function startMqttListener() {
  if (client) return client;

  startVitalsTimeoutWatcher();

  client = mqtt.connect(MQTT_BROKER_URL, mqttOptions);

  client.on("connect", () => {
    console.log(`Backend connected to MQTT Broker: ${MQTT_BROKER_URL}`);
    client.subscribe([STATUS_TOPIC, VITALS_TOPIC, ECG_TOPIC], { qos: 0 }, (err) => {
      if (err) {
        console.error("MQTT subscribe error:", err.message);
      } else {
        console.log(
          `Subscribed to MQTT topics: ${STATUS_TOPIC}, ${VITALS_TOPIC}, ${ECG_TOPIC}`
        );
      }
    });
  });

  client.on("message", (topic, payload) => {
    try {
      const raw = payload.toString("utf8").trim();
      if (!raw) return;

      const nowMs = Date.now();
      const nowIso = new Date(nowMs).toISOString();

      if (topic === STATUS_TOPIC) {
        const statusText = raw.toLowerCase();
        if (statusText === "offline") {
          markDeviceOffline(nowIso);
        } else if (statusText === "online") {
          markDeviceOnline(nowMs, nowIso);
        }
        return;
      }

      const parsed = JSON.parse(raw);

      if (topic === VITALS_TOPIC) {
        markDeviceOnline(nowMs, nowIso);

        latestVitals = {
          ...latestVitals,
          device_connected: true,
          heart_rate_bpm:
            typeof parsed.heart_rate_bpm === "number"
              ? parsed.heart_rate_bpm
              : latestVitals.heart_rate_bpm,
          heart_rate_valid:
            typeof parsed.heart_rate_valid === "boolean"
              ? parsed.heart_rate_valid
              : latestVitals.heart_rate_valid,
          spo2_percent:
            typeof parsed.spo2_percent === "number"
              ? parsed.spo2_percent
              : latestVitals.spo2_percent,
          spo2_valid:
            typeof parsed.spo2_valid === "boolean"
              ? parsed.spo2_valid
              : latestVitals.spo2_valid,
          temperature_c:
            typeof parsed.temperature_c === "number"
              ? parsed.temperature_c
              : latestVitals.temperature_c,
          temperature_valid:
            typeof parsed.temperature_valid === "boolean"
              ? parsed.temperature_valid
              : latestVitals.temperature_valid,
          ecg_source: parsed.ecg_source || latestVitals.ecg_source,
          simulated_ecg:
            typeof parsed.simulated_ecg === "boolean"
              ? parsed.simulated_ecg
              : latestVitals.simulated_ecg,
          last_vitals_at: nowIso,
          updated_at: nowIso,
        };
      } else if (topic === ECG_TOPIC) {
        const ecgVal =
          typeof parsed.ecg === "number"
            ? parsed.ecg
            : typeof parsed.value === "number"
              ? parsed.value
              : null;

        if (ecgVal !== null && !Number.isNaN(ecgVal)) {
          pushEcgSample(ecgVal);
          latestVitals = {
            ...latestVitals,
            device_connected: deviceConnected,
            ecg: ecgVal,
            ecg_source: parsed.source || "python_dataset",
            simulated_ecg:
              typeof parsed.simulated === "boolean" ? parsed.simulated : true,
            updated_at: nowIso,
          };
        }
      }
    } catch (err) {
      console.error(
        "MQTT payload parse error:",
        err.message,
        "| Raw:",
        payload.toString("utf8")
      );
    }
  });

  client.on("error", (err) => {
    console.error("MQTT client error:", err.message);
  });

  return client;
}

function getLatestVitals() {
  if (
    deviceConnected &&
    lastVitalsAt > 0 &&
    Date.now() - lastVitalsAt > VITALS_TIMEOUT_MS
  ) {
    markDeviceOffline();
  }

  return {
    ...latestVitals,
    device_connected: deviceConnected,
    ecg_history: ecgHistory,
  };
}

module.exports = {
  startMqttListener,
  getLatestVitals,
};
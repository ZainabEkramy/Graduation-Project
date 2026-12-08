import time
import json
import pandas as pd
import paho.mqtt.client as mqtt

# ===== MQTT SETTINGS =====
BROKER = "192.168.0.102"
PORT = 8883
TOPIC = "hisn/patient/data"

# ===== DATASET SETTINGS =====
CSV_FILE = "ecg.csv"

SAMPLE_RATE_HZ = 125

# ===== READ DATASET =====
df = pd.read_csv(CSV_FILE, header=None)

samples = pd.to_numeric(
    df.iloc[:, :140].stack(), errors="coerce"
).dropna().tolist()

if not samples:
    raise ValueError("No numeric ECG samples found in CSV!")

print(f"Loaded {len(samples)} ECG samples")

# ===== MQTT CONNECTION =====
client = mqtt.Client(
    mqtt.CallbackAPIVersion.VERSION2,
    client_id="HISN_ECG_Simulator"
)

# إعدادات TLS
client.tls_set(
    ca_certs="D:/GraduationProject/project/Certificate/ca.crt",
    tls_version=2,  # TLS 1.2 أو 1.3
)

client.connect(BROKER, PORT, 60)
client.loop_start()

print("Connected to MQTT")
print("Sending simulated ECG data...")

try:
    interval = 1 / SAMPLE_RATE_HZ

    for index, value in enumerate(samples):

        payload = {
            "ecg": float(value),
            "sample_index": index,
            "source": "dataset",
            "simulated": True
        }

        result = client.publish(
            TOPIC,
            json.dumps(payload),
            qos=1
        )

        if result.rc == mqtt.MQTT_ERR_SUCCESS:
            print(f"Sent sample {index}: {value}")

        time.sleep(interval)

    print("Dataset transmission completed.")

except KeyboardInterrupt:
    print("Simulation stopped.")

finally:
    client.disconnect()
    client.loop_stop()

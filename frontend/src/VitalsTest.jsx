import { useEffect, useState } from "react";

const API_BASE_URL = import.meta.env.VITE_API_URL || "http://localhost:5000";

export default function VitalsTest() {
  const [vitals, setVitals] = useState(null);
  const [ecgList, setEcgList] = useState([]);
  const [statusError, setStatusError] = useState("");

  useEffect(() => {
    let active = true;

    const loadVitals = async () => {
      try {
        const res = await fetch(`${API_BASE_URL}/api/vitals/latest`);
        if (!res.ok) throw new Error(`Status ${res.status}`);
        const json = await res.json();

        if (!active) return;
        setVitals(json);
        setStatusError("");

        if (typeof json.ecg === "number") {
          setEcgList((prev) => [...prev.slice(-29), json.ecg]);
        }
      } catch (err) {
        if (active) {
          setStatusError("مش عارف يوصل لـ /api/vitals/latest — تأكدي إن الـ Backend شغال والـ URL مظبوط");
        }
      }
    };

    loadVitals();
    const timer = setInterval(loadVitals, 2000);

    return () => {
      active = false;
      clearInterval(timer);
    };
  }, []);

  return (
    <div style={{ padding: "24px", direction: "rtl", fontFamily: "sans-serif" }}>
      <h2>اختبار قراءات المريض اللحظية — حِصن (HISN)</h2>

      {statusError && (
        <div style={{ color: "#b91c1c", background: "#fee2e2", padding: "10px", borderRadius: "8px", marginBottom: "16px" }}>
          {statusError}
        </div>
      )}

      {!vitals ? (
        <p>جاري تحميل القراءات...</p>
      ) : (
        <>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(180px, 1fr))", gap: "14px" }}>
            <div style={{ border: "1px solid #ddd", borderRadius: "10px", padding: "14px" }}>
              <div>Heart Rate (HR)</div>
              <strong style={{ fontSize: "22px" }}>
                {vitals.heart_rate_valid && vitals.heart_rate_bpm > 0
                  ? `${vitals.heart_rate_bpm} BPM`
                  : "-- BPM"}
              </strong>
            </div>

            <div style={{ border: "1px solid #ddd", borderRadius: "10px", padding: "14px" }}>
              <div>Oxygen (SpO2)</div>
              <strong style={{ fontSize: "22px" }}>
                {vitals.spo2_valid && vitals.spo2_percent > 0
                  ? `${vitals.spo2_percent} %`
                  : "-- %"}
              </strong>
            </div>

            <div style={{ border: "1px solid #ddd", borderRadius: "10px", padding: "14px" }}>
              <div>Temperature</div>
              <strong style={{ fontSize: "22px" }}>
                {vitals.temperature_valid
                  ? `${Number(vitals.temperature_c).toFixed(1)} °C`
                  : "-- °C"}
              </strong>
            </div>

            <div style={{ border: "1px solid #ddd", borderRadius: "10px", padding: "14px" }}>
              <div>Latest ECG</div>
              <strong style={{ fontSize: "22px" }}>
                {typeof vitals.ecg === "number" ? vitals.ecg.toFixed(5) : "--"}
              </strong>
            </div>
          </div>

          <div style={{ marginTop: "20px", border: "1px solid #ddd", borderRadius: "10px", padding: "14px" }}>
            <div><strong>آخر 30 قراءة ECG وصلت:</strong></div>
            <div style={{ direction: "ltr", fontFamily: "monospace", marginTop: "8px", wordBreak: "break-word" }}>
              {ecgList.length ? ecgList.map((v) => Number(v).toFixed(4)).join(" | ") : "No ECG yet"}
            </div>
          </div>

          <p style={{ marginTop: "12px", color: "#555" }}>
            آخر تحديث من الـ Backend: {vitals.updated_at ? new Date(vitals.updated_at).toLocaleTimeString() : "لم تصل بيانات بعد"}
          </p>
        </>
      )}
    </div>
  );
}
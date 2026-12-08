require("dotenv").config();

const express = require("express");
const cors = require("cors");

const healthRoutes = require("./routes/healthRoutes");
const authRoutes = require("./routes/authRoutes");
const notificationRoutes = require("./routes/notificationRoutes");
const patientRoutes = require("./routes/patientRoutes");

const { startMqttListener, getLatestVitals } = require("./services/mqttService");

const app = express();
const PORT = process.env.PORT || 5000;

// لازم cors يكون قبل أي route عشان الهيدر يتبعت صح
app.use(
  cors({
    origin: ["http://localhost:5173", "http://127.0.0.1:5173"],
    credentials: true,
  }),
);

app.use(express.json());

startMqttListener();

app.get("/api/vitals/latest", (req, res) => {
  res.json(getLatestVitals());
});

app.get("/", (req, res) => {
  res.status(200).json({
    message: "HISN Backend is running successfully!",
    status: "OK",
  });
});

app.use("/api/health", healthRoutes);
app.use("/api/auth", authRoutes);
app.use("/api/notifications", notificationRoutes);
app.use("/api/patients", patientRoutes);

app.listen(PORT, () => {
  console.log(`HISN Backend is running on http://localhost:${PORT}`);
});

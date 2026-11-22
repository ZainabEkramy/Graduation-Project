require("dotenv").config();

const express = require("express");
const cors = require("cors");

const healthRoutes = require("./routes/healthRoutes");
const authRoutes = require("./routes/authRoutes");
const notificationRoutes = require("./routes/notificationRoutes");

const app = express();
const PORT = process.env.PORT || 5000;
const patientRoutes = require("./routes/patientRoutes");

app.use(
  cors({
    origin: ["http://localhost:5173", "http://localhost:5174"],
  }),
);

app.use(express.json());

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

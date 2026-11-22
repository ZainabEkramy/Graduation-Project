const express = require("express");
const router = express.Router();

const { authenticateToken } = require("../middleware/authMiddleware");
const { authorizeRoles } = require("../middleware/roleMiddleware");

const {
  getAllPatients,
  createPatient,
  getPatientVisits,
  createMedicalVisit,
  getLatestPatientReading,
  markPatientsRecovered,
  getArchivedPatients,
} = require("../controllers/patientController");

// All patient routes require authentication and doctor role
router.use(authenticateToken);
router.use(authorizeRoles("doctor"));

// Get active patients
router.get("/", getAllPatients);

// Create a patient
router.post("/", createPatient);

// Get archived patients
router.get("/archive", getArchivedPatients);

// Mark multiple patients as recovered
router.patch("/recovered", markPatientsRecovered);
router.get("/:patientId/vital-readings/latest", getLatestPatientReading);
// Get all medical visits for a patient
router.get("/:patientId/visits", getPatientVisits);

// Add a new medical visit
router.post("/:patientId/visits", createMedicalVisit);

module.exports = router;

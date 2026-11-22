# HISN: AI-Powered Security Framework for Medical IoT Devices

![Project Status](https://img.shields.io/badge/Status-In%20Development-yellow)
![License](https://img.shields.io/badge/License-MIT-blue)
![Node.js](https://img.shields.io/badge/Backend-Node.js%20%7C%20Express-green)
![PostgreSQL](https://img.shields.io/badge/Database-PostgreSQL-blue)
![ESP32](https://img.shields.io/badge/Hardware-ESP32-red)
![MQTT](https://img.shields.io/badge/Protocol-MQTT-purple)

## 📖 Overview
**HISN** is a unified, AI-powered security framework designed to protect Medical Internet of Things (IoMT) devices. It integrates real-time vital-sign monitoring (ECG, SpO₂, Temperature) with cybersecurity threat detection and automated response. The system ensures data integrity from the edge device to the clinical dashboard, prioritizing patient safety.

## System Architecture
The system consists of three main layers:
1. **Edge Layer (Hardware):** ESP32 collecting vitals via MQTT.
2. **Backend Layer (Node.js):** Ingests MQTT data, authenticates devices, and manages the PostgreSQL database.
3. **Application Layer (Web):** Role-based dashboards for Doctors (Medical) and IT Admins (Security).

## Tech Stack
*   **Hardware:** ESP32, AD8232 (ECG), MAX30102 (SpO₂/HR), DS18B20 (Temp).
*   **Communication:** MQTT (Mosquitto Broker).
*   **Backend:** Node.js, Express.js, `pg` (PostgreSQL client), `mqtt.js`.
*   **Database:** PostgreSQL (Hosted locally/VM).
*   **Security:** JWT Authentication, Bcrypt (Password hashing).


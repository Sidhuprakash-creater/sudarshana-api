# 🛡️ SUDARSHANA AI: Truth Verification & Security Suite

**Team Name**: NOTHING  
**Team Number**: 11  
**Problem Statement**: 02 (Real-time Misinformation Flagging for Regional Language WhatsApp Forwards)  

### 👥 Team Members
*   **Sidhuprakash Jena**
*   **Tushar Ranjan Biswal**
*   **Shambhavi Singh**
*   **Bibhudutta Mohanty**
*   **Chandan Dash**

---



[![FastAPI](https://img.shields.io/badge/FastAPI-005571?style=for-the-badge&logo=fastapi)](https://fastapi.tiangolo.com/)
[![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev/)
[![Groq](https://img.shields.io/badge/Groq-Cloud-orange?style=for-the-badge)](https://groq.com/)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg?style=for-the-badge)](https://opensource.org/licenses/MIT)

**Sudarshana AI** is a next-generation misinformation detection and mobile security platform. Designed specifically for regional language contexts (Odia, Hindi, Bengali), it empowers users to verify viral forwards and analyze mobile app security in real-time.

---

## 🚀 Key Features

### 1. 🤖 Stealth Floating AI Assistant
A system-wide floating widget that allows users to verify misinformation without leaving their apps (WhatsApp, Telegram, etc.).
*   **Screen Scanning**: Uses OCR to scan screenshots and identify claims.
*   **Real-time Analysis**: Instant verification of text and images using Llama-3 Vision.

### 2. 🛡️ Security Shield (APK Analysis)
Static analysis for mobile applications to prevent spyware and malware.
*   **Permission Auditor**: Detects high-risk permissions (SMS access, Accessibility services).
*   **Risk Scoring**: Mathematical risk assessment based on permission profiles.

### 3. 🌍 Multilingual Fact-Checking
Deep integration with **MuRIL (Multilingual Representations for Indian Languages)** and **Groq Cloud** for high-accuracy assessment in:
*   **Odia**, **Hindi**, **Bengali**, **Telugu**, and **English**.

### 4. 🛰️ Early Warning System
Real-time integration with **Tavily Search** to identify and alert users about viral hoax campaigns circulating in their region.

---

## 🏗️ Technical Architecture

```mermaid
graph TD
    User((User)) -->|Interacts| FlutterApp[Flutter Mobile App]
    FlutterApp -->|API Request| FastAPI[FastAPI Backend]
    
    subgraph "AI Core"
    FastAPI -->|Check Claim| Groq[Groq Llama-3.1 API]
    FastAPI -->|Detect Intent| MuRIL[MuRIL Classifier]
    FastAPI -->|Search Evidence| Tavily[Tavily Search API]
    FastAPI -->|Vision OCR| GroqVision[Groq Vision API]
    end
    
    subgraph "Security Core"
    FastAPI -->|Decompile/Scan| PyAXML[Static APK Analyzer]
    end
```

---

## 🛠️ Tech Stack

*   **Frontend**: Flutter (Android/iOS)
*   **Backend**: FastAPI (Python 3.10+)
*   **AI/LLM**: Groq (Llama 3.1 70B & 8B), MuRIL (HuggingFace)
*   **Intelligence**: Tavily AI Search
*   **Mobile Tools**: Android Accessibility Services, Overlay API

---

## ⚙️ Setup & Installation

### Backend
1. **Environment Setup**:
   ```bash
   python -m venv venv
   source venv/bin/activate # Windows: venv\Scripts\activate
   pip install -r requirements.txt
   ```
2. **Configuration**: Create a `.env` file from `.env.example`.
3. **Run**:
   ```bash
   uvicorn api:app --host 0.0.0.0 --port 8000
   ```

### Frontend (Mobile)
1. Ensure Flutter is installed.
2. Run `flutter pub get` in the `frontend` directory.
3. Configure the `baseUrl` in `lib/services/api_service.dart`.
4. Deploy to your device:
   ```bash
   flutter run
   ```

---

## 📄 License
This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

---
*Developed for the Tech-for-Good Hackathon.*

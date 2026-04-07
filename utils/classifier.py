import re

class MurilDetector:
    """Lightweight keyword-based classifier (no torch/transformers needed for cloud)."""
    
    SUSPICIOUS_KEYWORDS = [
        "forward to", "free recharge", "government giving", "click the link",
        "share now", "whatsapp will be blocked", "magical cure", "free laptop",
        "100% guaranteed", "send to all contacts", "breaking news", "viral",
        "unesco declared", "secret revealed", "doctors hate", "limited time",
        "share immediately", "आगे भेजें", "फ्री रिचार्ज", "सरकार दे रही",
    ]

    def is_suspicious(self, text: str, threshold: float = 0.4):
        lower = text.lower()
        matched = [kw for kw in self.SUSPICIOUS_KEYWORDS if kw in lower]
        score = min(len(matched) * 0.25, 1.0)
        return score >= threshold, score

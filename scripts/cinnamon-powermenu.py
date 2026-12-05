#!/usr/bin/env python3
import sys
import subprocess
import os
from PyQt6.QtCore import Qt
from PyQt6.QtGui import QKeySequence, QShortcut
from PyQt6.QtWidgets import (
    QApplication,
    QWidget,
    QVBoxLayout,
    QPushButton,
    QLabel,
)

# Internationalization support
def load_translations():
    """Load translations based on system locale."""
    lang = os.environ.get("LANG") or os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or "pt_BR"
    lang = lang.split("_")[0].lower()

    translations = {
        "pt": {
            "title": "Menu de Energia",
            "poweroff": "⏻   Desligar",
            "reboot": "↻   Reiniciar",
            "lock": "🔒   Bloquear",
            "suspend": "☾   Suspender",
            "logout": "↩   Encerrar Sessão",
        },
        "en": {
            "title": "Power Menu",
            "poweroff": "⏻   Power Off",
            "reboot": "↻   Restart",
            "lock": "🔒   Lock",
            "suspend": "☾   Suspend",
            "logout": "↩   Log Out",
        },
        "es": {
            "title": "Menú de Energía",
            "poweroff": "⏻   Apagar",
            "reboot": "↻   Reiniciar",
            "lock": "🔒   Bloquear",
            "suspend": "☾   Suspender",
            "logout": "↩   Cerrar Sesión",
        },
        "fr": {
            "title": "Menu d'Alimentation",
            "poweroff": "⏻   Éteindre",
            "reboot": "↻   Redémarrer",
            "lock": "🔒   Verrouiller",
            "suspend": "☾   Mettre en veille",
            "logout": "↩   Déconnexion",
        },
        "de": {
            "title": "Energiemenü",
            "poweroff": "⏻   Herunterfahren",
            "reboot": "↻   Neu starten",
            "lock": "🔒   Sperren",
            "suspend": "☾   Ruhezustand",
            "logout": "↩   Abmelden",
        },
        "it": {
            "title": "Menu di Alimentazione",
            "poweroff": "⏻   Spegni",
            "reboot": "↻   Riavvia",
            "lock": "🔒   Blocca",
            "suspend": "☾   Sospendi",
            "logout": "↩   Disconnetti",
        },
    }

    if lang in translations:
        return translations[lang]
    elif "en" in translations:
        return translations["en"]
    else:
        return translations["pt"]


TR = load_translations()

# Paleta Catppuccin Mocha
C_BASE = "#1e1e2e"
C_SURFACE0 = "#313244"
C_SURFACE1 = "#45475a"
C_TEXT = "#cdd6f4"
C_BLUE = "#89b4fa"
C_RED = "#f38ba8"
C_PEACH = "#fab387"
C_YELLOW = "#f9e2af"
C_MAUVE = "#cba6f7"

STYLE_SHEET = f"""
QWidget {{
    background-color: {C_BASE};
    color: {C_TEXT};
    font-family: 'Sans-Serif';
    font-size: 13px;
}}

#TitleLabel {{
    font-size: 16px;
    font-weight: bold;
    color: {C_MAUVE};
    padding-bottom: 5px;
}}

QPushButton {{
    background-color: {C_SURFACE0};
    border: 1px solid {C_SURFACE1};
    border-radius: 8px;
    padding: 10px 15px;
    text-align: left;
    font-weight: 500;
    color: {C_TEXT};
}}

QPushButton:hover {{
    background-color: {C_SURFACE1};
    border-color: {C_BLUE};
}}

QPushButton#btn_power:hover {{ border-color: {C_RED}; color: {C_RED}; }}
QPushButton#btn_reboot:hover {{ border-color: {C_PEACH}; color: {C_PEACH}; }}
QPushButton#btn_lock:hover {{ border-color: {C_YELLOW}; color: {C_YELLOW}; }}
QPushButton#btn_suspend:hover {{ border-color: {C_BLUE}; color: {C_BLUE}; }}
QPushButton#btn_logout:hover {{ border-color: {C_MAUVE}; color: {C_MAUVE}; }}
"""


class PowerMenu(QWidget):
    def __init__(self):
        super().__init__()
        self.initUI()

    def initUI(self):
        self.setWindowFlags(
            Qt.WindowType.FramelessWindowHint
            | Qt.WindowType.WindowStaysOnTopHint
            | Qt.WindowType.Tool
        )
        self.setAttribute(Qt.WidgetAttribute.WA_TranslucentBackground, True)
        self.setStyleSheet(STYLE_SHEET)

        layout = QVBoxLayout()
        layout.setContentsMargins(20, 20, 20, 20)
        layout.setSpacing(10)

        container = QWidget(self)
        container.setObjectName("Container")
        container_layout = QVBoxLayout(container)
        container_layout.setContentsMargins(15, 15, 15, 15)
        container_layout.setSpacing(8)

        container.setStyleSheet(f"""
            QWidget#Container {{
                background-color: {C_BASE};
                border: 2px solid {C_SURFACE1};
                border-radius: 14px;
            }}
        """)

        title = QLabel(TR["title"], container)
        title.setObjectName("TitleLabel")
        title.setAlignment(Qt.AlignmentFlag.AlignCenter)
        container_layout.addWidget(title)

        options = [
            ("btn_power", TR["poweroff"], self.poweroff),
            ("btn_reboot", TR["reboot"], self.reboot),
            ("btn_lock", TR["lock"], self.lock),
            ("btn_suspend", TR["suspend"], self.suspend),
            ("btn_logout", TR["logout"], self.logout),
        ]

        for obj_name, text, func in options:
            btn = QPushButton(text, container)
            btn.setObjectName(obj_name)
            btn.setCursor(Qt.CursorShape.PointingHandCursor)
            btn.clicked.connect(func)
            container_layout.addWidget(btn)

        layout.addWidget(container)
        self.setLayout(layout)

        self.shortcut_esc = QShortcut(QKeySequence(Qt.Key.Key_Escape), self)
        self.shortcut_esc.activated.connect(self.close)

        self.adjustSize()
        self.center_on_screen()

    def center_on_screen(self):
        screen = QApplication.primaryScreen().geometry()
        size = self.geometry()
        self.move(
            (screen.width() - size.width()) // 2,
            (screen.height() - size.height()) // 2,
        )

    def closeEvent(self, event):
        QApplication.quit()
        event.accept()

    def poweroff(self):
        subprocess.Popen(["systemctl", "poweroff"])
        self.close()

    def reboot(self):
        subprocess.Popen(["systemctl", "reboot"])
        self.close()

    def lock(self):
        subprocess.Popen(["cinnamon-screensaver-command", "-l"])
        self.close()

    def suspend(self):
        subprocess.Popen(["systemctl", "suspend"])
        self.close()

    def logout(self):
        subprocess.Popen(["cinnamon-session-quit", "--logout", "--no-prompt"])
        self.close()


if __name__ == "__main__":
    app = QApplication(sys.argv)
    menu = PowerMenu()
    menu.show()
    sys.exit(app.exec())

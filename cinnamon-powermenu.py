#!/usr/bin/env python3
import sys
import subprocess
from PyQt6.QtCore import Qt, QTimer
from PyQt6.QtGui import QFont, QKeySequence, QShortcut
from PyQt6.QtWidgets import (
    QApplication,
    QWidget,
    QVBoxLayout,
    QPushButton,
    QLabel,
    QGraphicsDropShadowEffect,
)

# Paleta Catppuccin Mocha
C_BASE = "#1e1e2e"
C_MANTLE = "#181825"
C_SURFACE0 = "#313244"
C_SURFACE1 = "#45475a"
C_TEXT = "#cdd6f4"
C_SUBTEXT = "#a6adc8"
C_BLUE = "#89b4fa"
C_RED = "#f38ba8"
C_PEACH = "#fab387"
C_YELLOW = "#f9e2af"
C_MAUVE = "#cba6f7"
C_GREEN = "#a6e3a1"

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

        # Container principal com bordas arredondadas e sombra
        container = QWidget(self)
        container.setObjectName("Container")
        container_layout = QVBoxLayout(container)
        container_layout.setContentsMargins(15, 15, 15, 15)
        container_layout.setSpacing(8)

        # Estilo inline para o container garantir o fundo e bordas
        container.setStyleSheet(f"""
            QWidget#Container {{
                background-color: {C_BASE};
                border: 2px solid {C_SURFACE1};
                border-radius: 14px;
            }}
        """)

        # Título
        title = QLabel("Menu de Energia", container)
        title.setObjectName("TitleLabel")
        title.setAlignment(Qt.AlignmentFlag.AlignCenter)
        container_layout.addWidget(title)

        # Opções do Menu
        options = [
            ("btn_power", "⏻   Desligar", self.poweroff),
            ("btn_reboot", "🔄   Reiniciar", self.reboot),
            ("btn_lock", "🔒   Bloquear", self.lock),
            ("btn_suspend", "💤   Suspender", self.suspend),
            ("btn_logout", "🚪   Encerrar Sessão", self.logout),
        ]

        for obj_name, text, func in options:
            btn = QPushButton(text, container)
            btn.setObjectName(obj_name)
            btn.setCursor(Qt.CursorShape.PointingHandCursor)
            btn.clicked.connect(func)
            container_layout.addWidget(btn)

        layout.addWidget(container)
        self.setLayout(layout)

        # Atalho ESC para fechar
        self.shortcut_esc = QShortcut(QKeySequence(Qt.Key.Key_Escape), self)
        self.shortcut_esc.activated.connect(self.close)

        # Ajustar tamanho e centralizar na tela atual
        self.adjustSize()
        self.center_on_screen()

    def center_on_screen(self):
        screen = QApplication.primaryScreen().geometry()
        size = self.geometry()
        self.move(
            (screen.width() - size.width()) // 2,
            (screen.height() - size.height()) // 2,
        )

    def focusOutEvent(self, event):
        # Fecha o menu se perder o foco (clicar fora)
        self.close()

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

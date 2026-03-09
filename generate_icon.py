import sys
from PySide6.QtGui import QImage, QPainter, QColor, QPen, QBrush, QLinearGradient, QRadialGradient, QFont
from PySide6.QtCore import Qt, QRectF

def create_icon():
    size = 1024
    image = QImage(size, size, QImage.Format_ARGB32)
    image.fill(Qt.transparent)
    
    painter = QPainter(image)
    painter.setRenderHint(QPainter.Antialiasing)
    
    # Beautiful macOS-style squircle background
    gradient = QLinearGradient(0, 0, 0, size)
    gradient.setColorAt(0, QColor(90, 85, 220)) # Top: Bright Purple
    gradient.setColorAt(1, QColor(45, 40, 120)) # Bottom: Darker Purple
    
    painter.setBrush(QBrush(gradient))
    painter.setPen(Qt.NoPen)
    
    rect = QRectF(64, 64, size - 128, size - 128)
    painter.drawRoundedRect(rect, 220, 220)
    
    # Draw a stylized glowing white computer mouse shape
    painter.setBrush(QBrush(QColor(255, 255, 255, 240)))
    mouse_rect = QRectF(size/2 - 140, size/2 - 220, 280, 440)
    painter.drawRoundedRect(mouse_rect, 140, 140)
    
    # Mouse scroll wheel
    painter.setBrush(QBrush(QColor(100, 95, 230)))
    wheel_rect = QRectF(size/2 - 20, size/2 - 160, 40, 100)
    painter.drawRoundedRect(wheel_rect, 20, 20)
    
    # Add a glowing center to the scroll wheel
    wheel_glow = QLinearGradient(size/2, size/2 - 160, size/2, size/2 - 60)
    wheel_glow.setColorAt(0, QColor(150, 200, 255))
    wheel_glow.setColorAt(1, QColor(100, 95, 230))
    painter.setBrush(QBrush(wheel_glow))
    painter.drawRoundedRect(wheel_rect, 20, 20)
    
    painter.end()
    image.save("icon.png")

if __name__ == "__main__":
    create_icon()

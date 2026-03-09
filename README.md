# 👻 GhostType

**GhostType** is a modern, lightweight macOS application that displays your keystrokes and mouse clicks on-screen in real-time. It is the perfect tool for screencasts, presentations, tutorials, and pair programming, allowing your audience to clearly see your inputs.

Inspired by tools like KeyCastr and Mouseposé, GhostType is built natively with Swift for maximum performance and minimal battery impact.

<p align="center">
  <img src="icon.png" alt="GhostType Icon" width="200"/>
</p>

## ✨ Features

- **Real-time Keystroke Display:** Shows the keys you type in a sleek, customizable on-screen overlay.
- **Mouse Click Visualization:** Highlights mouse clicks so your audience never misses an interaction.
- **Native macOS Performance:** Written purely in Swift, utilizing native macOS APIs for a fast, resource-efficient experience.
- **Customizable Appearance:** Tweak the display settings to match your personal style or presentation needs.

## 📦 Installation

To install GhostType, simply download the pre-built binary:

1. Go to the [Releases](https://github.com/anucha-p/GhostType/releases) page of this repository.
2. Download the latest `GhostType.zip` file.
3. Unzip the file and drag the `GhostType.app` into your `Applications` folder.
4. Launch the application.

> **Note on Permissions:** GhostType requires **Accessibility** and **Input Monitoring** permissions in macOS to capture and display your keystrokes and mouse clicks globally. macOS will prompt you to grant these permissions upon first launch.

## 🛠️ Building from Source

If you prefer to build the app from source yourself, you can do so easily using the provided build script.

### Prerequisites
- macOS
- Xcode Command Line Tools (or full Xcode) installed. You can install these by running `xcode-select --install` in your terminal.

### Steps
1. Clone this repository:
   ```bash
   git clone https://github.com/anucha-p/GhostType.git
   cd GhostType
   ```
2. Run the build script:
   ```bash
   ./build.sh
   ```
3. The compiled app and a distributable ZIP file will be placed in the `build/` directory.

## 🤝 Contributing

Contributions, issues, and feature requests are welcome! Feel free to check the [issues page](https://github.com/anucha-p/GhostType/issues).

## 📄 License

This project is licensed under the **MIT Non-Commercial License** - see the [LICENSE](LICENSE) file for details. This means you are free to use, modify, and distribute the source code for personal or educational purposes, but **commercial use is strictly prohibited**.

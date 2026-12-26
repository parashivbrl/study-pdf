# Study PDF: Windows to iPhone Setup and Sideloading Guide

This guide is for building the **Study PDF** reader on a Windows PC and installing it on an iPhone, without a Mac and without a paid Apple Developer Program membership.

Study PDF is a Flutter app with a real PDF engine, local file access, and a home-screen icon. It cannot run inside Expo Go.

---

## 1. Workflow

Use this path only:

| Step | What happens |
| :--- | :--- |
| Preview on Windows | Flutter runs the app on this PC so the look and reading flow can be checked quickly |
| Cloud Mac build | GitHub Actions builds an unsigned `.ipa` on `macos-latest` |
| Sideload | Sideloadly signs the `.ipa` with a free Apple ID and installs it on the iPhone |

A cloud build usually takes **15–40 minutes**. Trigger it only when you want a new iPhone install, not after every small edit.

---

## 2. Accounts

All of these can be free:

* **Cursor** on the Windows PC
* **Free Apple ID** — no $99/year membership required
* **GitHub account** with Actions enabled
* **iPhone** running iOS 16 or newer

GitHub Free includes a monthly Actions allowance. Private-repository Mac builds use that allowance quickly, because a standard Mac runner is billed at about **$0.062 per minute**. Public repositories can use standard runners for free. For this personal app, either:

* keep the repository **public**, or
* keep it **private** and run the iOS workflow only when you need a new `.ipa`

Do not build on every push.

---

## 3. Software on the Windows PC

Install these before the first iPhone build:

1. **Git for Windows**
2. **Flutter SDK** (stable), extracted to a path with no spaces, for example `%USERPROFILE%\develop\flutter`
3. Add `%USERPROFILE%\develop\flutter\bin` to your user **PATH**
4. **Windows Developer Mode**: Settings → Privacy & Security → For developers → Developer Mode. Flutter plugins, including the PDF engine, need this for symbolic links
5. **Visual Studio 2022 or newer** with the **Desktop development with C++** workload, so the app can be previewed on Windows
6. About **15 GB** free disk space

Sideloading tools:

* **iTunes for Windows**, desktop installer from [apple.com](https://www.apple.com/itunes/download/), **not** the Microsoft Store
* **iCloud for Windows** is optional for sideloading. Apple's current official download is the [Microsoft Store version](https://support.apple.com/en-us/103232); there is no separate desktop installer to download from apple.com.
* **Sideloadly** from [sideloadly.io](https://sideloadly.io)

You do not need to sign in to iTunes or iCloud. Do not uninstall the Microsoft Store iCloud app just to sideload.

If the iPhone is not detected, first confirm that the desktop iTunes version is installed, connect the unlocked phone, tap **Trust**, then restart Windows and try another USB port or cable. Sideloadly's device-detection troubleshooting may also recommend reinstalling Apple's device support components.

---

## 4. Prepare the iPhone

1. Connect the iPhone to the PC with USB, unlock it, and tap **Trust**
2. Open iTunes once and confirm the device appears
3. Open Sideloadly once
4. On the iPhone, open **Settings → Privacy & Security → Developer Mode**, turn it **On**, and restart
5. After restart, confirm Developer Mode

Developer Mode may stay hidden until the phone has been paired with this computer.

---

## 5. Preview the app on Windows

In the project folder:

```powershell
flutter pub get
flutter run -d windows
```

Use this preview for layout, themes, recents, and reading controls. Final reading comfort still needs a check on the iPhone.

---

## 6. Cloud-build the unsigned IPA

The workflow lives at `.github/workflows/ios-build.yml`. It is **manual**:

1. Push the project to GitHub
2. Open the repository on GitHub.com
3. Open **Actions → Build iOS IPA**
4. Click **Run workflow**
5. Wait for the green check, often 15–40 minutes
6. Download the `ios-unsigned-ipa` artifact
7. Extract the zip to get `StudyPDF-unsigned.ipa`

The workflow:

* runs on `macos-latest`
* installs Flutter
* runs `flutter build ios --release --no-codesign`
* wraps `Runner.app` in a `Payload` folder
* zips that as an `.ipa`

Keep the bundle ID **`com.parashivbrl.studypdf`**. Changing it makes iOS treat the result as a different app, and reading progress will not carry over.

---

## 7. Sideload onto the iPhone

First install: use USB.

1. Open **Sideloadly**
2. Drag `StudyPDF-unsigned.ipa` into the IPA box
3. Enter your free Apple ID email
4. Leave the bundle ID unchanged
5. Click **Start**
6. If asked, enter the Apple ID password and any two-factor code

Then trust the profile:

**Settings → General → VPN & Device Management → [your Apple ID] → Trust**

Later refreshes can use Wi-Fi:

1. First enable Wi-Fi sync in iTunes: select the iPhone → **Summary** → **Sync with this iPhone over Wi-Fi**
2. In Sideloadly, enable **Wi-Fi Sideloading**
3. Keep the Sideloadly daemon running
4. Keep the PC and iPhone on the same Wi-Fi, with the iPhone unlocked when a refresh starts

---

## 8. Free Apple ID limits

These limits come from Apple, not from Sideloadly:

| Limit | Free Apple ID |
| :--- | :--- |
| How long an install opens | **7 days** (168 hours from signing) |
| Sideloaded apps on one device | **3** |
| New App IDs | **10 per 7 days** |

When the 7 days end, the icon stays on the Home Screen but the app will not open until it is signed again. Reinstall with the **same Apple ID** and the **same bundle ID** to keep recents, preferences, and reading position.

Do not invent a new bundle ID for each install. That burns App IDs and creates a fresh empty app.

---

## 9. Troubleshooting

* **GitHub build fails:** copy the red Actions log into Cursor and ask for a fix, then run the workflow again
* **Sideloadly sees no device:** uninstall Store versions of Apple apps, install apple.com iTunes and iCloud, restart, open iTunes, tap Trust
* **Untrusted Developer:** trust the Apple ID under VPN & Device Management
* **App will not open after a week:** refresh with Sideloadly; data stays if the bundle ID did not change
* **Maximum sideloaded apps:** delete an unused sideloaded app, then install again
* **Maximum App ID limit:** wait until older App IDs age out of the 7-day window; reuse the existing Study PDF bundle ID

---

## 10. What this app needs from the phone

Study PDF copies imported PDFs into its own library so recents survive relaunch. Keep enough free storage for the textbooks you actually read. Password-protected PDFs will ask for the password when opened.

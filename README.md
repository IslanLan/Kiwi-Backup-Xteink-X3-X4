
Kiwi Backup v8.3 — Xteink X4 & X3 (CrossInk 2.0)

Kiwi Backup is a lightweight, portable Windows utility designed to unlock full Wi-Fi library backups, remote file management, reading statistics extraction, and microSD speed testing for the Xteink X4 and X3 e-readers—keeping your microSD card safely inside your device.
Compatibility Note: Built and thoroughly tested on a stock Xteink X4 running CrossInk 2.0. Since the Xteink X3 shares the exact same ESP32-C3 hardware and web server system, it is designed to work identically on the X3.

Why Does It Exist?

The built-in File Transfer web interface on CrossInk 2.0 lets you upload, rename, move, or delete individual files, but it does not allow you to download and back up your entire /books library and other visible folders at once—forcing users to repeatedly eject the spring-loaded microSD card.
Furthermore, because the Xteink runs on an ESP32-C3 with limited internal RAM, downloading dozens of books through standard tools often causes Wi-Fi drops, corrupted files, or freezes.
Kiwi Backup acts as a patient, protective assistant that handles the entire backup automatically while keeping your e-reader cool, stable, and responsive.

How It Keeps Your Device & SD Card Healthy

• One File at a Time & Instant Memory Release: Transfers a single file at a time and immediately closes each connection (Connection: close) so the e-reader reclaims its RAM right away.
• Smart Breathing Room & Backoff: Takes short, automatic cooling pauses between folders (300ms) and after every file (2s to 6s depending on file size). If Wi-Fi slows down or drops, it automatically increases its waiting time so the e-reader can clear its buffers.
• Smart Priority Queue (Lightest First): Backs up loose root files, My Clippings.txt, and fonts first, then downloads /books from lightest to heaviest—leaving risky large files for last so your core library is secured first.
• Byte-for-Byte Integrity Auditing: Compares every downloaded file against its exact original byte size on the SD card. If Wi-Fi hiccups mid-transfer, the incomplete file is immediately deleted and retried cleanly.
• Auto-Recovery Radar: If the e-reader's Wi-Fi drops, the program doesn't crash—it waits and pings the device every few seconds until it comes back online, resuming right where it left off.
• Smart File Size Triage: Files over 20 MB are blocked from Wi-Fi transfer (to prevent timeouts), while heavy files (9.9 MB – 20 MB) trigger a warning and are moved to the end of the queue with a clean checklist at the end for manual card reader copy.

Full Feature Suite (v8.3)


1.  Shielded SD Card Backup (Module 1)

• Extracts your entire /books folder, cover images (/bmp), My Clippings.txt (highlights), custom fonts, and all visible directories (non-. folders) into a timestamped folder (Downloads\Kiwi_ArquivosSD_YYYY-MM-DD_HH-mm).

2.  Reading Statistics Extractor (Module 2)

• Spins up a local Wi-Fi receiver on your PC (port 8085) to capture CrossInk's reading counters: total hours read, sessions, pages read, daily reading streaks, and per-book progress.
• Saves both raw .json data and a clean, human-readable .txt summary report.
• (Note: Due to CrossInk 2.0's firmware design, this is a one-way extraction to your PC for safekeeping—it does not push stats back into the e-reader).

3.  Highlights & Clippings Extractor (Module 3)

• Combines direct /My Clippings.txt extraction from the SD card with the local Wi-Fi sync receiver to back up your highlighted quotes, chapter titles, and exact page numbers.
• (Like statistics, this is a one-way backup from the device to your PC).

4.  Kiwi File Manager with Mouse Support (Module 4)

• Browse your Xteink's SD card folders directly from Windows using either your mouse (graphical point-and-click Out-GridView window) or keyboard shortcuts.
• Create folders, rename, move, or delete items, and perform Safe Uploads with automatic > 20 MB protection, 9.9 MB risk prompts, and post-upload byte verification directly on the SD card.

5.  Wi-Fi MicroSD Card Health Check & Speed Test (Module 5)

• Queries system telemetry (/api/status) and runs a timed 256 KB read/write benchmark directly over Wi-Fi, measuring real-world KB/s transfer speeds and grading your microSD card's health (Class A Excellent, Class B Good, or Slow/Fragmented Warning).

 How to Download & Use

1. Go to the Releases section on the right side of this page and download Kiwi_Backup_X3_X4.exe (or run the open-source Kiwi_Backup_X3_X4.ps1 script directly).
2. Connect your Xteink X4 / X3 to the same Wi-Fi network as your PC.
3. Open File Transfer on the e-reader (for Modules 1, 4, and 5) or Sync Server (for Modules 2 and 3), follow the on-screen step-by-step instructions, and run!
Windows SmartScreen Note: Because this is an independent open-source utility without a paid Microsoft developer certificate, Windows may show a SmartScreen prompt on first launch. Click "More info" → "Run anyway", or inspect and run the .ps1 source file directly.
Developed by PlainPaperly • Released under the MIT License.

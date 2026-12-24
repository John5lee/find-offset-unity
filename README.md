<div align="center">

<img src="assets/banner.svg" width="100%" alt="Find Offset Unity"/>

<br/>

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg?style=for-the-badge)](LICENSE)
![iOS 14+](https://img.shields.io/badge/iOS-14%2B-111827?style=for-the-badge&logo=apple&logoColor=white)
![arm64](https://img.shields.io/badge/arch-arm64-FF5A1F?style=for-the-badge)
[![GitHub](https://img.shields.io/badge/GitHub-FindOffsetUnity-181717?style=for-the-badge&logo=github&logoColor=white)](https://github.com/OpsNexusDev/FindOffsetUnity)

<br/>

**Dylib dump offset runtime cho iOS** — inject vào app/game rồi **dump tự động** offset Objective-C, Mach-O symbols và IL2CPP `dump.cs` ngay trên iPhone.<br/>Không cần Xcode. Không cần PC. Chỉ cần mở app.

</div>

---

## ✨ Tính năng

| | |
|---|---|
| 🚀 **Auto-dump** | Tự dump khi mở app — tắt toggle là hủy luôn tiến trình đang chạy |
| 🗂️ **4 loại dữ liệu** | ObjC runtime theo từng image → Mach-O symtab → IL2CPP `dump.cs` → `global-metadata.dat` + `UnityFramework` |
| 🪟 **Panel kính mờ 3 tab** | `Dump` (log + progress lớn) · `Cài đặt` (6 toggle + cỡ log S/M/L) · `About` |
| 📤 **Xuất file** | `NexusOffsets.txt`, `dump.cs`, `global-metadata.dat` ra Downloads qua document picker |
| 🔥 **Panel hot-update** | Sửa `panel.json` rồi push — dylib tự cập nhật UI, không cần build lại |
| 🧠 **Dump il2cpp 5 đường** | File metadata → `__DATA` → quét heap bằng `vm_read` → MetaReg → runtime walk — snapshot metadata trước khi dump, không crash app |
| 🛡️ **Chống debug** | Tự tắt khi thấy debugger (sysctl `P_TRACED`), chuỗi nhạy cảm mã hóa XOR, tên class trung tính |
| 🎛️ **Nút nổi avatar** | Rung 1 giây khi load xong — cảm giác "đã vào việc" |

---

## 🚀 Cách dùng

```
1️⃣  Build `NexusOffsetDump.dylib` bằng `build.sh` (máy Mac + Xcode)
2️⃣  Inject dylib vào app/game (vd: NexusSign)
3️⃣  Mở app  →  bấm nút nổi  →  xem tiến trình dump
4️⃣  Xong bấm Export, lấy file trong Downloads
```

> 🎮 Game Unity (IL2CPP) cho kết quả đầy đủ nhất. Đã test trên **Free Fire**, đang hoàn thiện cho **Liên Quân (AoV)**.

---

## 🔨 Build

Chạy `./build.sh` trên máy Mac có Xcode (iOS SDK):

- 🖥️ 1 lệnh `clang -arch arm64 -dynamiclib` kèm strip (`-Os -Wl,-x`)
- 📦 Output: **`NexusOffsetDump.dylib`** ngay tại thư mục gốc repo

---

## 📂 Cấu trúc

```
FindOffsetUnity/
├── Tweaks/NexusOffsetDump/
│   ├── NexusOffsetDump.m      # Panel UI + pipeline dump + hot-update
│   ├── NexusMetadataDump.m    # Parse global-metadata.dat (il2cpp v24–31)
│   ├── panel.json             # Cấu hình giao diện hot-update
│   └── README.md              # Chi tiết kỹ thuật từng bước dump
├── build.sh                 # Build dylib (macOS + Xcode)
└── LICENSE
```

---

<div align="center">

## 👤 About

<img src="https://www.gravatar.com/avatar/82eee8057a6aba3e195c07f5826b28a75170a92aff88abfc7407f2a04d20d8e2?s=240" width="110" alt="NexusDev"/>

**Hồ Đức Minh — NexusDev** 🇻🇳

[![Telegram](https://img.shields.io/badge/Telegram-zheevipv1-2E7BFF?style=for-the-badge&logo=telegram&logoColor=white)](https://t.me/zheevipv1)
[![GitHub](https://img.shields.io/badge/GitHub-OpsNexusDev-181717?style=for-the-badge&logo=github&logoColor=white)](https://github.com/OpsNexusDev/FindOffsetUnity)

📄 **MIT License** — xem [LICENSE](LICENSE)

<img src="assets/footer.svg" width="100%" alt=""/>

</div>

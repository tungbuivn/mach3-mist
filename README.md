## Deploy vào C:\Mach3

```bat
deploy.bat
```

| Tham số | Ý nghĩa |
|---------|---------|
| *(không)* | Build + copy |
| `-nobuild` | Chỉ copy (đã build sẵn) |
| `-mach C:\Mach3` | Thư mục Mach3 |
| `-profile Mach3Mill` | Thư mục macros theo profile |

Đóng Mach3 trước khi deploy nếu DLL đang bị khóa.

## Tạo GitHub Release

```bat
release.bat
release.bat v0.1.0
release.bat v1.2.3 -nobuild
```

Cần đã `gh auth login`. Zip nằm ở `dist\MistPulse-vX.Y.Z.zip`.

## Cấu hình

Config Plugins → MistPulse → **CONFIG**, hoặc sửa `C:\Mach3\MistPulse.ini`:

```ini
[Timer]
OnMs=1000
OffMs=5000
```

| Key | Ý nghĩa | Mặc định |
|-----|---------|----------|
| `OnMs` | Mist ON (ms) | 1000 |
| `OffMs` | Mist OFF / nghỉ (ms) | 5000 |

Phạm vi: **1–3600000** ms. Plugin đọc lại INI ~ mỗi 2 giây.

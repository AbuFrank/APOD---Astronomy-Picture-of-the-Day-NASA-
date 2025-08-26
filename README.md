# 🌌 APOD Wallpaper Script

Fetches the **NASA Astronomy Picture of the Day (APOD)** and sets it as your desktop wallpaper.  
- Saves images to `~/Pictures/APOD/`  
- Saves metadata notes (`apod-YYYY-MM-DD.txt`) to your Desktop  
- Keeps only the **latest 10 files** in each folder  
- Skips videos and non-image entries  
- Works across Linux desktops by letting you configure the wallpaper command

---

## 🔧 Setup

### Install dependencies

   ```bash
   sudo pacman -S curl jq file # Arch/Manjaro
   # or your distro’s equivalents
   ```

### Get a free API key from https://api.nasa.gov

The default DEMO_KEY works but is very rate-limited.

### Install the script

Save the script to:

```bash
~/.local/bin/apod-wallpaper.sh
chmod +x ~/.local/bin/apod-wallpaper.sh
```

### Set environment variables (in `~.zshrc` or `~/.bashrc`):

```bash
# NASA API key
export APOD_API_KEY="your_api_key_here"

# Wallpaper command — must accept a single file path
# KDE Plasma:
export APOD_WALL_CMD="plasma-apply-wallpaperimage"
# GNOME:
export APOD_WALL_CMD="gsettings set org.gnome.desktop.background picture-uri file://"
# XFCE:
export APOD_WALL_CMD="xfconf-query -c xfce4-desktop \
  -p /backdrop/screen0/monitor0/workspace0/last-image -s"
```

Reload your shell:

```bash
source ~/.zshrc
```

### Test manually

```bash
~/.local/bin/apod-wallpaper.sh
```

## 🔄 Automation

### Create a service file:

`~/.config/systemd/user/apod-wallpaper.service`

```ini
[Unit]
Description=Set APOD wallpaper

[Service]
Type=oneshot
ExecStart=%h/.local/bin/apod-wallpaper.sh
Environment=APOD_API_KEY=%E{APOD_API_KEY}
Environment=APOD_WALL_CMD=%E{APOD_WALL_CMD}
```

### Create a timer file

`~/.config/systemd/user/apod-wallpaper.timer`

```ini
[Unit]
Description=Run APOD wallpaper daily

[Timer]
OnCalendar=*-*-* 08:00:00
Persistent=true

[Install]
WantedBy=timers.target
```

### Enable it

```bash
systemctl --user daemon-reload
systemctl --user enable --now apod-wallpaper.timer
```

## 🖼 Output

* Images → ~/Pictures/APOD/apod-YYYY-MM-DD.jpg
* Notes → ~/Desktop/apod-YYYY-MM-DD.txt
* Keeps the latest 10 in each location, older ones pruned automatically.

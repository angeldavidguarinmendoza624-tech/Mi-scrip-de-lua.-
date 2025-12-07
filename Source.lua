#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Xmodded Premium - GUI local con barra de carga, botón SKIP y guardado de posición.
Guarda/restaura posición en position.json en la misma carpeta.
"""

import tkinter as tk
from tkinter import ttk
import json
import os
import time
import threading
import math

POS_FILE = "position.json"

def load_position():
    if os.path.exists(POS_FILE):
        try:
            with open(POS_FILE, "r", encoding="utf-8") as f:
                return json.load(f)
        except Exception:
            return None
    return None

def save_position(geom):
    # geom: string "WxH+X+Y"
    # parse
    try:
        parts = geom.split("+")
        wh = parts[0].split("x")
        w = int(wh[0])
        h = int(wh[1])
        x = int(parts[1])
        y = int(parts[2])
        data = {"width": w, "height": h, "x": x, "y": y, "timestamp": time.time()}
        with open(POS_FILE, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2)
        return True
    except Exception as e:
        print("Error guardando posición:", e)
        return False

def geom_from_data(data):
    try:
        return f"{data['width']}x{data['height']}+{data['x']}+{data['y']}"
    except Exception:
        return None

class App:
    def __init__(self, root):
        self.root = root
        root.title("Xmodded Premium")
        root.minsize(420, 240)

        # Try restore position
        data = load_position()
        if data:
            g = geom_from_data(data)
            if g:
                try:
                    root.geometry(g)
                except Exception:
                    pass

        # Immediately save current geometry (instant save on open)
        root.update_idletasks()
        save_position(root.winfo_geometry())

        # Main frame
        self.main_frame = ttk.Frame(root, padding=12)
        self.main_frame.pack(fill="both", expand=True)

        # Loading overlay
        self.loading_overlay = tk.Toplevel(root)
        self.loading_overlay.overrideredirect(True)  # no border
        self.loading_overlay.attributes("-topmost", True)
        self.center_overlay()
        self.loading_overlay.configure(bg="#111")

        # Make overlay cover parent roughly
        self.update_overlay_size()

        # Progress bar and skip button on overlay
        self.progress_var = tk.IntVar(value=0)
        pbar = ttk.Progressbar(self.loading_overlay, orient="horizontal",
                               length=380, mode="determinate",
                               maximum=100, variable=self.progress_var)
        pbar.pack(padx=20, pady=(40, 10))

        self.progress_label = ttk.Label(self.loading_overlay, text="Cargando: 0%")
        self.progress_label.pack(pady=(0, 8))

        skip_btn = ttk.Button(self.loading_overlay, text="SKIP", command=self.skip_loading)
        skip_btn.pack(pady=(0, 20))

        # Content in main window (hidden until overlay closed)
        self.header = tk.Label(self.main_frame, text="Xmodded Premium", font=("Segoe UI", 20, "bold"))
        self.header.pack(pady=(10, 6))

        # RGB animated label
        self.rgb_label = tk.Label(self.main_frame, text="RGB lento hacia un lado", font=("Segoe UI", 14))
        self.rgb_label.pack(pady=(4, 16))

        btn_frame = ttk.Frame(self.main_frame)
        btn_frame.pack(pady=6)

        save_btn = ttk.Button(btn_frame, text="Guardar posición", command=self.on_save_position)
        save_btn.grid(row=0, column=0, padx=6)

        save_instant_btn = ttk.Button(btn_frame, text="Guardar instantáneo", command=self.on_save_position)
        save_instant_btn.grid(row=0, column=1, padx=6)

        close_btn = ttk.Button(btn_frame, text="Cerrar", command=root.destroy)
        close_btn.grid(row=0, column=2, padx=6)

        # Bind close to also save final position
        root.protocol("WM_DELETE_WINDOW", self.on_close)

        # Start animations & progress in threads to keep UI responsive
        self.keep_running = True
        self.loading_running = True

        threading.Thread(target=self.run_progress, daemon=True).start()
        # Start RGB animation in tkinter mainloop via after
        self.rgb_phase = 0.0
        self.animate_rgb()

        # Also update overlay size on root move/resize so overlay stays centered
        root.bind("<Configure>", lambda e: self.update_overlay_position())

    def center_overlay(self):
        self.loading_overlay.update_idletasks()
        parent = self.root
        parent.update_idletasks()
        px = parent.winfo_rootx()
        py = parent.winfo_rooty()
        pw = parent.winfo_width()
        ph = parent.winfo_height()
        ow = 420
        oh = 140
        ox = px + max(0, (pw - ow)//2)
        oy = py + max(0, (ph - oh)//2)
        self.loading_overlay.geometry(f"{ow}x{oh}+{ox}+{oy}")

    def update_overlay_size(self):
        # center overlay over root window
        try:
            self.center_overlay()
        except Exception:
            pass

    def update_overlay_position(self):
        # Called on root configure events; keep overlay centered
        if self.loading_running:
            self.update_overlay_size()

    def skip_loading(self):
        # Immediately close overlay
        self.loading_running = False
        try:
            self.loading_overlay.destroy()
        except Exception:
            pass

    def run_progress(self):
        # Simulate loading from 0 to 100 with small sleeps; allow SKIP to cancel
        for i in range(101):
            if not self.loading_running:
                break
            time.sleep(0.06)  # controls speed; 0.06s * 100 = ~6s total
            # update on main thread
            self.root.after(0, self.progress_var.set, i)
            self.root.after(0, self.progress_label.config, {"text": f"Cargando: {i}%"})
        # close overlay if still present
        if self.loading_running:
            self.loading_running = False
            self.root.after(200, lambda: self.loading_overlay.destroy())

    def animate_rgb(self):
        # Create a slow RGB shifting color that "moves" phase to one side
        # We'll compute an RGB color by varying hue over time (sinusoids)
        # Advance phase slowly to get "lento" effect.
        self.rgb_phase += 0.02  # control speed; smaller => slower
        # produce three channels using sine waves shifted so colors move
        r = int((math.sin(self.rgb_phase) + 1)/2 * 255)
        g = int((math.sin(self.rgb_phase + 2.0) + 1)/2 * 255)
        b = int((math.sin(self.rgb_phase + 4.0) + 1)/2 * 255)
        color = f"#{r:02x}{g:02x}{b:02x}"
        try:
            self.header.config(fg=color)
            self.rgb_label.config(fg=color)
        except Exception:
            pass
        if self.keep_running:
            # schedule next step
            self.root.after(50, self.animate_rgb)  # ~20fps; smooth enough

    def on_save_position(self):
        g = self.root.winfo_geometry()
        ok = save_position(g)
        if ok:
            # show quick feedback by changing button text briefly
            # simpler: flash title
            old = self.root.title()
            self.root.title("Posición guardada ✅")
            self.root.after(1000, lambda: self.root.title(old))

    def on_close(self):
        # save position and quit
        save_position(self.root.winfo_geometry())
        self.keep_running = False
        try:
            self.root.destroy()
        except Exception:
            pass

if __name__ == "__main__":
    root = tk.Tk()
    app = App(root)
    root.mainloop()

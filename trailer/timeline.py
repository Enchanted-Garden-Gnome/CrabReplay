"""The trailer's structure, read by music.py, cards.py and cut.py. Seconds, on a grid of 120 beats a minute."""
FPS, W, H = 30, 1920, 1080
BEAT = 0.5
LOGO, FEATURES, FAST, END, TOTAL = 4.0, 8.0, 20.0, 34.0, 40.0
SLOW, JUMP = 20.0, 25.0
# start, end, title, line under it
SECTIONS = [
    (8.0, 11.5, "EVERY RUN RECORDED", "Press F9 to keep it"),
    (11.5, 15.0, "PICK ANY ISLAND", "Start watching wherever you like"),
    (15.0, 20.0, "FLY ANYWHERE", "Free camera, even while paused"),
    (20.0, 24.5, "SLOW IT DOWN", "From 0.1x to 4x speed"),
    (24.5, 28.0, "JUMP TO ANY MOMENT", "Just click the timeline"),
    (28.0, 30.5, "SEE THE WHOLE RUN", "Portals, items, health, shields, kills and crystals"),
    (30.5, 34.0, "CHECK YOUR BUILD", "Your inventory at any moment of the run"),
]
FADE_IN, FADE_OUT = 0.3, 1.0
FLASHES = [(LOGO, 0.6), (END, 0.5)] + [(s[0], 0.2) for s in SECTIONS]
DIM = [(LOGO, FEATURES, 0.3), (END, TOTAL, 0.4)]

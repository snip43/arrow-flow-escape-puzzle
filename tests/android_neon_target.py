"""Screen geometry for the Neon 720x1280 acceptance AVD."""
import android_stage_1e_3b_2 as q

CYAN = bytes.fromhex("22e6f5")
MINT = bytes.fromhex("8df8f6")
PINK = bytes.fromhex("ff496d")
SURFACE = bytes.fromhex("101d35")


class NeonTarget(q.Campaign):
    game_background = bytes.fromhex("040a1b")
    background_point = (10, 300)  # Outside the decorative corner and all foreground controls.
    classic_ink = ("8df8f6", "ffc64b")
    switch_rows = (420, 510, 610)
    control_points = {
        "continue_menu": (360, 620), "levels": (230, 1190), "next": (360, 852),
        "legacy_hint": (605, 1197), "paid_continue": (360, 877), "failure_retry": (360, 995),
        "menu_settings": (620, 1190), "board_settings": (70, 55), "settings_back": (360, 1198),
    }

    def press(self, x, y):
        # A real touch held across input frames, including on software GLES.
        self.shell("input", "swipe", str(x), str(y), str(x), str(y), "140")

    @staticmethod
    def mark(p):
        play = q.color(p, 104, 618)
        modes_differ = q.color(p, 94, 753) != q.color(p, 401, 753)
        # Require the original raster logo too; a missing art material is a failure.
        logo = p[100*q.ROW:260*q.ROW]
        return play in (CYAN, bytes.fromhex("007e9b")) and modes_differ and logo.count(bytes.fromhex("ffffff")) > 15

    def menu_ready(self):
        q.classic.wait_for(lambda: self.focused() and self.mark(self.game_pixels(1280)), "Visible neon menu and artwork")

    @staticmethod
    def patrol(p):
        lane = p[295*q.ROW:1020*q.ROW]
        return lane.count(PINK) > 50 and lane.count(MINT) > 100

    @staticmethod
    def settings_switches(p):
        # Toggle faces in the rightmost column vs the left-hand labels.
        return all(q.color(p, 350, y) == SURFACE and q.color(p, 590, y) != SURFACE for y in (415, 508, 606))

    def hub(self):
        self.press(510, 760)
        self.screen(lambda p: q.color(p,100,1048)==CYAN and not self.mark(p), "Rush hub")

    def levels(self):
        self.press(360, 1190)
        self.screen(lambda p: q.color(p,470,245)==CYAN, "Rush level selector")

    def board_one(self):
        self.hub()
        self.levels()
        self.press(103, 359)
        self.screen(self.patrol, "Rush board, patrol and arrows")

    def tutorial_arrow(self, key, ink=MINT):
        # Each of the three tutorial paths has its own vertical lane.
        # Sample the shaft on the current frame because translated guidance wraps.
        pixels=self.game_pixels(1280)
        lane={"A":360,"B":175,"C":452}[key]
        for x in (lane,lane-2,lane+2):
            ys=[y for y in range(395,972) if q.color(pixels,x,y)==ink]
            if len(ys)>15:
                return x,ys[len(ys)//2]
        raise RuntimeError(f"No visible tutorial arrow {key}")

    def classic_board(self):
        self.press(173, 760)
        self.screen(lambda p: q.color(p,115,245)==CYAN, "Classic level selector")
        self.press(110, 430)
        q.classic.wait_for(lambda: self.has_arrow(1,"B"), "Classic tutorial arrow B")

    def settings(self, mode):
        self.press(452 if mode=="rush" else 70, 55)
        self.screen(self.settings_switches, "Game settings")

    @staticmethod
    def board_limits(pixels):
        face = bytes.fromhex("ffffff") if q.color(pixels,10,300)==bytes.fromhex("f4f7ff") else SURFACE
        scan=[y for y in range(180,1060) if q.color(pixels,55,y)==face]
        if not scan:
            raise RuntimeError("Classic board frame is missing")
        return min(scan),max(scan)

    @staticmethod
    def cell_point(row,cell,limits):
        top,bottom=limits
        step=min(656/(row["width"]+.6),(bottom-top-4)/(row["height"]+.6))
        return (round(360+(cell[0]+.5-row["width"]/2)*step),
                round((top+bottom)/2+(cell[1]+.5-row["height"]/2)*step))

    def arrow(self, level, arrow_id):
        row=q.classic.CATALOG[level-1]
        cell=next(a["path"][0] for a in row["arrows"] if a["id"]==arrow_id)
        return self.cell_point(row,cell,self.board_limits(self.game_pixels(1280)))

    def matches_checkpoint(self, cp):
        pixels=self.game_pixels(1280)
        try:
            limits=self.board_limits(pixels)
        except RuntimeError:
            return False
        row=q.classic.CATALOG[cp["level"]-1]
        for arrow in row["arrows"]:
            x,y=self.cell_point(row,arrow["path"][0],limits)
            colors={q.color(pixels,x+dx,y+dy).hex() for dx in (-2,0,2) for dy in (-2,0,2)}
            if arrow["id"] in cp["removed"]:
                if colors.intersection(self.classic_ink):
                    return False
            elif self.classic_ink[int(arrow["id"]==cp["hint"])] not in colors:
                return False
        return True

    def has_arrow(self, level, arrow_id):
        try:
            x,y=self.arrow(level,arrow_id)
        except RuntimeError:
            return False
        pixels=self.game_pixels(1280)
        ink = bytes.fromhex("087c92") if q.color(pixels,10,300)==bytes.fromhex("f4f7ff") else MINT
        return any(q.color(pixels,x+dx,y+dy) == ink for dx in (-3,0,3) for dy in (-3,0,3))

    def move(self, level, arrow_id):
        q.classic.wait_for(lambda: self.has_arrow(level, arrow_id), "Visible Classic arrow "+arrow_id)
        self.tap(*self.arrow(level, arrow_id))
        q.classic.wait_for(lambda: not self.has_arrow(level, arrow_id), "Classic arrow did not leave "+arrow_id)

-- Scene.lua: the animated mining scene (vein, pickaxe, drill, particles).
-- Stonedeep.lua creates it with ns.CreateScene(parent) and drives it with the methods below.
-- Textures live in media\ and are made by tools\make-art.js.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
local random, floor, min, max = math.random, math.floor, math.min, math.max

local W, H = 300, 150
local VEIN_SIZE = 112
local VEIN_Y = -12
local GUARD_SIZE = 120 -- Guardian sprites: 256x128 sheets, frame A left half, frame B right half
local PICK_SIZE = 76
-- Where the pick and drill touch the vein, relative to the scene's center.
local PICK_TIP_X, PICK_TIP_Y = -44, -4
local DRILL_TIP_X, DRILL_TIP_Y = 46, -16
local DRILL_W, DRILL_H = 104, 52
local DRILL_HIDDEN_OFFSET = 150 -- how far right the drill starts when it slides in

local function rgb(c) return c[1], c[2], c[3] end

function ns.CreateScene(parent)
    local S = {}

    local scene = CreateFrame("Button", nil, parent)
    scene:SetSize(W, H)
    scene:SetClipsChildren(true)
    scene:RegisterForClicks("LeftButtonDown")
    S.frame = scene

    -- Cave wall, with a darker floor
    local wall = scene:CreateTexture(nil, "BACKGROUND", nil, 0)
    wall:SetAllPoints()
    wall:SetTexture(MEDIA .. "wall")
    local floorShade = scene:CreateTexture(nil, "BACKGROUND", nil, 1)
    floorShade:SetPoint("BOTTOMLEFT")
    floorShade:SetPoint("BOTTOMRIGHT")
    floorShade:SetHeight(30)
    floorShade:SetColorTexture(0, 0, 0, 0.35)

    local function edge(p1, p2, w, h)
        local t = scene:CreateTexture(nil, "BORDER")
        t:SetColorTexture(0, 0, 0, 0.85)
        t:SetPoint(p1); t:SetPoint(p2)
        if w then t:SetWidth(w) else t:SetHeight(h) end
    end
    edge("TOPLEFT", "TOPRIGHT", nil, 2); edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2)
    edge("TOPLEFT", "BOTTOMLEFT", 2); edge("TOPRIGHT", "BOTTOMRIGHT", 2)

    -- The vein: rock + ore flecks (or a gem) + ooze + cracks, all stacked
    local vein = CreateFrame("Frame", nil, scene)
    vein:SetSize(VEIN_SIZE, VEIN_SIZE)
    vein:SetPoint("CENTER", 0, VEIN_Y)
    local function veinLayer(file, sub)
        local t = vein:CreateTexture(nil, "ARTWORK", nil, sub)
        t:SetAllPoints()
        t:SetTexture(MEDIA .. file)
        return t
    end
    local rock = veinLayer("vein_rock", 0)
    local ore = veinLayer("vein_ore", 1)
    local gem = veinLayer("vein_gem", 2)
    local ooze = veinLayer("vein_ooze", 3)
    local cracks = { veinLayer("vein_cracks1", 4), veinLayer("vein_cracks2", 4), veinLayer("vein_cracks3", 4) }
    for _, c in ipairs(cracks) do c:Hide() end
    gem:Hide(); ooze:Hide()
    -- Hardened strata: the deepest crack art turned upside down and tinted in the colour of the
    -- Guardian whose seal is above, so hardened rock reads differently from layers 1-3. (A
    -- placeholder for a dedicated strata_overlay texture.)
    local hardened = veinLayer("vein_cracks3", 5)
    hardened:SetTexCoord(1, 0, 1, 0)
    hardened:SetAlpha(0.35)
    hardened:Hide()

    -- A sleeping Guardian (one new Guardian per expedition): its idle frame as a dark silhouette
    -- behind the vein and the seal, peeking out around them. A scene texture, so it draws under
    -- every child frame (vein, seal, pick).
    -- Boss-beat state lives in one table (the scene's OnUpdate is near Lua's 60-upvalue limit).
    -- vignetteT: boss intro darkness left (0.3 s); sleeper*: the sleeping Guardian.
    local beat = { vignetteT = 0, sleeperT = 0, sleeperZ = 0 }
    beat.sleeper = scene:CreateTexture(nil, "BACKGROUND", nil, 3)
    beat.sleeper:SetSize(GUARD_SIZE * 1.15, GUARD_SIZE * 1.15)
    beat.sleeper:SetTexCoord(0, 0.5, 0, 1)
    beat.sleeper:SetVertexColor(0.15, 0.15, 0.2)
    beat.sleeper:SetAlpha(0.6)
    beat.sleeper:Hide()

    -- A Guardian stands where the vein would be. The vein is hidden while it is up.
    local guard = CreateFrame("Frame", nil, scene)
    guard:SetSize(GUARD_SIZE, GUARD_SIZE)
    guard:SetPoint("CENTER", 0, VEIN_Y)
    guard:SetFrameLevel(vein:GetFrameLevel())
    local gTex = guard:CreateTexture(nil, "ARTWORK", nil, 0)
    gTex:SetAllPoints()
    local gFlash = guard:CreateTexture(nil, "ARTWORK", nil, 1) -- additive copy for hit flashes
    gFlash:SetAllPoints()
    gFlash:SetBlendMode("ADD")
    gFlash:Hide()
    guard:Hide()

    -- A copy that plays the death animation while the next block pops in.
    local ghost = CreateFrame("Frame", nil, scene)
    ghost:SetSize(GUARD_SIZE, GUARD_SIZE)
    ghost:SetPoint("CENTER", 0, VEIN_Y)
    ghost:SetFrameLevel(vein:GetFrameLevel() + 1)
    local ghostTex = ghost:CreateTexture(nil, "ARTWORK", nil, 0)
    ghostTex:SetAllPoints()
    local ghostFlash = ghost:CreateTexture(nil, "ARTWORK", nil, 1)
    ghostFlash:SetAllPoints()
    ghostFlash:SetBlendMode("ADD")
    ghost:Hide()

    -- The drill (behind the pick, in front of the vein)
    local drill = CreateFrame("Frame", nil, scene)
    drill:SetSize(DRILL_W, DRILL_H)
    drill:SetFrameLevel(vein:GetFrameLevel() + 1)
    local bit = drill:CreateTexture(nil, "ARTWORK", nil, 0)
    bit:SetSize(DRILL_H, DRILL_H)
    bit:SetPoint("LEFT")
    bit:SetTexture(MEDIA .. "drill_bit")
    bit:SetTexCoord(0, 0.25, 0, 1)
    local body = drill:CreateTexture(nil, "ARTWORK", nil, 1)
    body:SetSize(DRILL_H, DRILL_H)
    body:SetPoint("LEFT", bit, "RIGHT", -4, 0)
    body:SetTexture(MEDIA .. "drill_body")
    local plate = drill:CreateTexture(nil, "ARTWORK", nil, 2)
    plate:SetAllPoints(body)
    plate:SetTexture(MEDIA .. "drill_plate")
    drill:Hide()

    -- The pickaxe. Its textures rotate around the bottom of the handle when it swings.
    local pick = CreateFrame("Frame", nil, scene)
    pick:SetSize(PICK_SIZE, PICK_SIZE)
    pick:SetFrameLevel(vein:GetFrameLevel() + 2)
    -- The head's tip sits at about (87%, 47% from top) of the pick texture.
    pick:SetPoint("BOTTOMLEFT", scene, "CENTER", PICK_TIP_X - PICK_SIZE * 0.87, PICK_TIP_Y - PICK_SIZE * 0.53)
    local handle = pick:CreateTexture(nil, "ARTWORK", nil, 0)
    handle:SetAllPoints()
    handle:SetTexture(MEDIA .. "pick_handle")
    local head = pick:CreateTexture(nil, "ARTWORK", nil, 1)
    head:SetAllPoints()
    head:SetTexture(MEDIA .. "pick_head")
    -- Recklessness (red) and Cold Blood (icy blue) light the pick head up.
    local headGlow = pick:CreateTexture(nil, "ARTWORK", nil, 2)
    headGlow:SetAllPoints()
    headGlow:SetTexture(MEDIA .. "pick_head")
    headGlow:SetBlendMode("ADD")
    headGlow:Hide()

    local originX, originY = PICK_SIZE * 3.5 / 32, PICK_SIZE * 2.5 / 32
    local function swingAnim(tex)
        local g = tex:CreateAnimationGroup()
        local up = g:CreateAnimation("Rotation")
        up:SetDegrees(45); up:SetDuration(0.08); up:SetOrder(1); up:SetSmoothing("OUT")
        up:SetOrigin("BOTTOMLEFT", originX, originY)
        local down = g:CreateAnimation("Rotation")
        down:SetDegrees(-45); down:SetDuration(0.06); down:SetOrder(2); down:SetSmoothing("IN")
        down:SetOrigin("BOTTOMLEFT", originX, originY)
        return g
    end
    local swingHandle, swingHead, swingGlow = swingAnim(handle), swingAnim(head), swingAnim(headGlow)

    -- Goblin Land Mines lie on the cave floor, one per stocked mine (up to 7), lights blinking.
    local MINE_SIZE = VEIN_SIZE / 4
    local FLOOR_Y = 8 -- just above the XP bar
    local mineLayer = CreateFrame("Frame", nil, scene)
    mineLayer:SetAllPoints()
    mineLayer:SetFrameLevel(vein:GetFrameLevel() + 3)
    local mines = {}
    local function mineX(i) return (i - 4) * (MINE_SIZE + 2) end
    for i = 1, 7 do
        local m = mineLayer:CreateTexture(nil, "ARTWORK", nil, 0)
        m:SetSize(MINE_SIZE, MINE_SIZE)
        m:SetPoint("BOTTOM", scene, "BOTTOM", mineX(i), FLOOR_Y)
        m:SetTexture(MEDIA .. "landmine")
        m:Hide()
        local blink = mineLayer:CreateTexture(nil, "ARTWORK", nil, 1)
        blink:SetAllPoints(m)
        blink:SetTexture(MEDIA .. "landmine")
        blink:SetBlendMode("ADD")
        blink:SetVertexColor(1, 0.15, 0.1)
        blink:Hide()
        mines[i] = { tex = m, blink = blink }
    end

    -- Effects layer on top of everything
    local fx = CreateFrame("Frame", nil, scene)
    fx:SetAllPoints()
    fx:SetFrameLevel(vein:GetFrameLevel() + 5)

    local function pool(n, file, blend)
        local p = { i = 0 }
        for k = 1, n do
            local t = fx:CreateTexture(nil, "OVERLAY")
            t:SetTexture(MEDIA .. file)
            if blend then t:SetBlendMode(blend) end
            t:Hide()
            p[k] = { tex = t, alive = false }
        end
        function p:next() self.i = self.i % #self + 1; return self[self.i] end
        return p
    end
    local chips = pool(28, "chip")
    local smokes = pool(8, "smoke")
    local sparks = pool(24, "spark", "ADD")
    -- Gadget art: 32x32 textures are drawn at a quarter of the vein (same pixel size),
    -- the 64x64 explosion at half of it.
    local booms = pool(8, "explosion", "ADD")
    local sticks = pool(3, "dynamite")
    local balls = pool(2, "chip")       -- grenades: a dark chip on an arc
    local flyMines = pool(7, "landmine") -- mines on their way to go off

    -- Seaforium Charge: a white flash in the shape of the vein.
    local seaFlash = fx:CreateTexture(nil, "OVERLAY")
    seaFlash:SetTexture(MEDIA .. "vein_rock")
    seaFlash:SetBlendMode("ADD")
    seaFlash:SetSize(VEIN_SIZE * 1.05, VEIN_SIZE * 1.05)
    seaFlash:SetPoint("CENTER", fx, "CENTER", 0, VEIN_Y)
    seaFlash:Hide()

    -- Explosive Sheep and the Mechanical Dragonling use their round item icons for now
    -- (no sprites for them yet).
    local ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
    local sheep = fx:CreateTexture(nil, "ARTWORK")
    sheep:SetSize(26, 26)
    sheep:SetMask(ROUND_MASK)
    sheep:Hide()
    local dragon = fx:CreateTexture(nil, "ARTWORK")
    dragon:SetSize(26, 26)
    dragon:SetMask(ROUND_MASK)
    dragon:Hide()

    -- Boss intro darkness: under the banner (same frame, lower layer), over the vein and Guardian
    beat.vignette = fx:CreateTexture(nil, "ARTWORK", nil, -8)
    beat.vignette:SetAllPoints()
    beat.vignette:SetColorTexture(0, 0, 0, 1)
    beat.vignette:Hide()

    local banner = fx:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    -- Below the layer / level labels, and wrapping inside the clipped scene.
    banner:SetPoint("TOP", 0, -22)
    banner:SetWidth(280)
    banner:SetWordWrap(true)
    banner:SetJustifyH("CENTER")
    banner:SetShadowOffset(1, -1)
    banner:Hide()

    local layerLabel = fx:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    layerLabel:SetPoint("TOPLEFT", 7, -6)
    layerLabel:SetShadowOffset(1, -1)

    local levelLabel = fx:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    levelLabel:SetPoint("TOPRIGHT", -7, -6)
    levelLabel:SetShadowOffset(1, -1)

    -- Miner XP bar along the bottom edge, inside the border. It takes the mouse for its tooltip.
    local xpBar = CreateFrame("StatusBar", nil, scene)
    xpBar:SetSize(W - 4, 6)
    xpBar:SetPoint("BOTTOM", 0, 2)
    xpBar:SetFrameLevel(fx:GetFrameLevel() + 1)
    xpBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    xpBar:SetStatusBarColor(0.75, 0.55, 1.0)
    xpBar:SetMinMaxValues(0, 1)
    xpBar:EnableMouse(true)
    local xpBg = xpBar:CreateTexture(nil, "BACKGROUND")
    xpBg:SetAllPoints()
    xpBg:SetColorTexture(0, 0, 0, 0.5)
    S.xpBar = xpBar

    -- Seismic Slam charge: a row of small pips just above the XP bar.
    local PIPS = 20
    local pips = {}
    for i = 1, PIPS do
        local p = fx:CreateTexture(nil, "OVERLAY")
        p:SetSize(4, 4)
        p:SetPoint("BOTTOM", scene, "BOTTOM", (i - (PIPS + 1) / 2) * 6, 11)
        p:Hide()
        pips[i] = p
    end

    ------------------------------------------------------------------
    -- Particles
    ------------------------------------------------------------------
    local function spawnChip(x, y, dir, r, g, b)
        local c = chips:next()
        c.x, c.y = x, y
        c.vx = dir * (30 + random() * 100)
        c.vy = 40 + random() * 120
        c.t, c.life = 0, 0.55 + random() * 0.35
        c.rot, c.spin = random() * 6.28, (random() - 0.5) * 18
        local s = 5 + random() * 7
        c.tex:SetSize(s, s)
        c.tex:SetVertexColor(r, g, b)
        c.tex:SetAlpha(1)
        c.tex:Show()
        c.alive = true
    end

    -- vy: optional upward drift in px/s (healing sparks rise).
    local function spawnSpark(x, y, size, r, g, b, life, vy)
        local s = sparks:next()
        s.x, s.y, s.size, s.vy = x, y, size, vy
        s.t, s.life = 0, life or 0.35
        s.tex:SetVertexColor(r, g, b)
        s.tex:ClearAllPoints()
        s.tex:SetPoint("CENTER", fx, "CENTER", x, y)
        s.tex:Show()
        s.alive = true
    end

    local function spawnSmoke(x, y)
        local s = smokes:next()
        s.x, s.y = x, y
        s.t, s.life = 0, 1.2
        s.tex:Show()
        s.alive = true
    end

    -- An explosion burst: grows and fades out. size = finished width in px.
    local function spawnBoom(x, y, size, life, r, g, b)
        local e = booms:next()
        e.x, e.y, e.size = x, y, size
        e.t, e.life = 0, life or 0.45
        e.tex:SetVertexColor(r or 1, g or 1, b or 1)
        e.tex:ClearAllPoints()
        e.tex:SetPoint("CENTER", fx, "CENTER", x, y)
        e.tex:SetSize(size * 0.5, size * 0.5)
        e.tex:SetAlpha(1)
        e.tex:Show()
        e.alive = true
    end

    -- Something thrown along an arc from (x0, y0) to (x1, y1) over `life` seconds; onLand runs
    -- when it gets there. spin = radians per second.
    local function throw(p, x0, y0, x1, y1, life, arc, size, spin, onLand)
        local o = p:next()
        if o.alive and o.onLand then o.onLand() end -- reusing one still in the air: land it now
        o.x0, o.y0, o.x1, o.y1, o.arc, o.spin, o.onLand = x0, y0, x1, y1, arc, spin, onLand
        o.t, o.life = 0, life
        o.tex:SetSize(size, size)
        o.tex:SetRotation(0)
        o.tex:ClearAllPoints()
        o.tex:SetPoint("CENTER", fx, "CENTER", x0, y0)
        o.tex:Show()
        o.alive = true
        return o
    end
    local function updateThrown(p, dt)
        for k = 1, #p do
            local o = p[k]
            if o.alive then
                o.t = o.t + dt
                local f = min(1, o.t / o.life)
                local x = o.x0 + (o.x1 - o.x0) * f
                local y = o.y0 + (o.y1 - o.y0) * f + o.arc * 4 * f * (1 - f)
                o.tex:ClearAllPoints()
                o.tex:SetPoint("CENTER", fx, "CENTER", x, y)
                if o.spin ~= 0 then o.tex:SetRotation(o.spin * o.t) end
                if f >= 1 then
                    o.alive = false
                    o.tex:Hide()
                    local land = o.onLand
                    o.onLand = nil
                    if land then land() end
                end
            end
        end
    end

    local function updateParticles(dt)
        for k = 1, #chips do
            local c = chips[k]
            if c.alive then
                c.t = c.t + dt
                if c.t >= c.life then
                    c.alive = false; c.tex:Hide()
                else
                    c.vy = c.vy - 420 * dt
                    c.x, c.y = c.x + c.vx * dt, c.y + c.vy * dt
                    c.rot = c.rot + c.spin * dt
                    c.tex:ClearAllPoints()
                    c.tex:SetPoint("CENTER", fx, "CENTER", c.x, c.y)
                    c.tex:SetRotation(c.rot)
                    local f = c.t / c.life
                    if f > 0.7 then c.tex:SetAlpha((1 - f) / 0.3) end
                end
            end
        end
        for k = 1, #sparks do
            local s = sparks[k]
            if s.alive then
                s.t = s.t + dt
                if s.t >= s.life then
                    s.alive = false; s.tex:Hide()
                else
                    local f = s.t / s.life
                    local size = s.size * (0.4 + 0.8 * min(1, f * 3))
                    s.tex:SetSize(size, size)
                    s.tex:SetAlpha(1 - f)
                    if s.vy then
                        s.y = s.y + s.vy * dt
                        s.tex:ClearAllPoints()
                        s.tex:SetPoint("CENTER", fx, "CENTER", s.x, s.y)
                    end
                end
            end
        end
        for k = 1, #smokes do
            local s = smokes[k]
            if s.alive then
                s.t = s.t + dt
                if s.t >= s.life then
                    s.alive = false; s.tex:Hide()
                else
                    local f = s.t / s.life
                    local size = 8 + 18 * f
                    s.tex:SetSize(size, size)
                    s.tex:ClearAllPoints()
                    s.tex:SetPoint("CENTER", fx, "CENTER", s.x + 6 * f, s.y + 26 * f)
                    s.tex:SetAlpha(0.55 * (1 - f))
                end
            end
        end
        for k = 1, #booms do
            local e = booms[k]
            if e.alive then
                e.t = e.t + dt
                if e.t >= e.life then
                    e.alive = false; e.tex:Hide()
                else
                    local f = e.t / e.life
                    local size = e.size * (0.5 + 0.6 * min(1, f * 2.5))
                    e.tex:SetSize(size, size)
                    e.tex:SetAlpha(f < 0.4 and 1 or (1 - f) / 0.6)
                end
            end
        end
        updateThrown(sticks, dt)
        updateThrown(balls, dt)
        updateThrown(flyMines, dt)
    end

    ------------------------------------------------------------------
    -- State
    ------------------------------------------------------------------
    local look            -- current block look (colors, kind)
    local shake = 0       -- vein shake time left
    local sceneShake = 0  -- whole-scene shake time left (Guardian spawn, Seismic Slam)
    local pop = 1         -- 0..1 pop-in progress for a new vein
    local pendingImpact   -- seconds until the pick lands
    local pendingCrit
    local drillLevel = 0
    local drillKnown = false
    local slide = 1       -- 0..1 drill slide-in progress
    local drillMult = 1
    local bitT, chipAcc, smokeAcc, jitterT = 0, 0, 0, 0
    local jx, jy = 0, 0
    local twinkle = 0
    local bannerT = 0
    local bannerQueue = {}
    -- Guardian animation
    local guardT = 0         -- idle clock (bob and frame swap)
    local guardFrame = 0     -- 0 = frame A, 1 = frame B
    local spawn = 1          -- 0..1 spawn progress
    local flashT = 0         -- hit flash time left
    local drillFlashAcc = 0
    local healing, healAcc = false, 0
    local dying = 1          -- 0..1 death animation progress (1 = done)
    local pipFlash = 0
    local slamCount, slamTotal
    local shakeAmp = 3       -- whole-scene shake strength in px
    local heavy = false      -- boss intro: the next landing drops further and shakes longer
    local knockT = 0         -- Stagger knock-back time left
    -- Gadgets and class effects
    local shownMines = 0
    local mineT = 0          -- clock for the blinking lights
    local boots, bootsAcc = false, 0
    local burning, burnAcc = false, 0
    local sieve = 0
    local reckless, coldT = false, 0
    local dragonOn, dragonT = false, 0
    local sheepT, sheepLife -- sheep walking in: time so far and walk time (nil = no sheep)
    local seaT = 0           -- Seaforium flash time left
    local mineQueue = {}     -- mines still to go off (Guardian: one every 0.1 s)
    -- Up and right of the vein, above the drill: clear of the pick and its swing.
    local DRAGON_X, DRAGON_Y = 84, 30

    local function isGuardian() return look and look.kind == "guardian" end

    local function oreColor()
        if not look then return 0.8, 0.8, 0.8 end
        if look.kind == "guardian" and look.color then return rgb(look.color) end
        if look.kind == "gem" then return rgb(look.gemColor) end
        return rgb(look.oreColor)
    end

    local function setGuardFrame(tex, frame)
        tex:SetTexCoord(frame * 0.5, frame * 0.5 + 0.5, 0, 1)
    end

    local function impact(crit)
        shake = crit and 0.18 or 0.1
        if isGuardian() then flashT = 0.08 end
        local r, g, b = oreColor()
        for _ = 1, crit and 9 or 5 do
            if random() < 0.5 then spawnChip(PICK_TIP_X, PICK_TIP_Y, -1, r, g, b)
            else spawnChip(PICK_TIP_X, PICK_TIP_Y, -1, 0.6, 0.58, 0.55) end
        end
        if crit then
            spawnSpark(PICK_TIP_X, PICK_TIP_Y, 44, 1, 0.85, 0.2, 0.35)
        else
            spawnSpark(PICK_TIP_X, PICK_TIP_Y, 18, 1, 0.95, 0.8, 0.15)
        end
    end

    local function showBanner(text, r, g, b)
        banner:SetText(text)
        banner:SetTextColor(r or 1, g or 0.82, b or 0)
        banner:SetAlpha(1)
        banner:Show()
        bannerT = 2.5
    end

    ------------------------------------------------------------------
    -- Public methods
    ------------------------------------------------------------------
    -- look = { kind, oreColor, gemColor, rockTint, wallTint, [sprite, color, tint] for Guardians }
    function S:SetLook(l)
        local wasGuardian = isGuardian()
        look = l
        wall:SetVertexColor(rgb(l.wallTint))
        if l.kind == "guardian" then
            vein:Hide()
            gTex:SetTexture(MEDIA .. (l.sprite or "g_wolf"))
            gFlash:SetTexture(MEDIA .. (l.sprite or "g_wolf"))
            if l.tint then gTex:SetVertexColor(rgb(l.tint)) else gTex:SetVertexColor(1, 1, 1) end
            setGuardFrame(gTex, guardFrame); setGuardFrame(gFlash, guardFrame)
            guard:Show()
            if not wasGuardian then spawn = 0 end
            return
        end
        guard:Hide()
        vein:Show()
        rock:SetVertexColor(rgb(l.rockTint))
        if l.kind == "gem" then
            ore:Hide(); gem:Show(); gem:SetVertexColor(rgb(l.gemColor))
        else
            gem:Hide(); ore:Show(); ore:SetVertexColor(rgb(l.oreColor))
        end
        ooze:SetShown(l.kind == "ooze")
    end

    -- frac = HP left (1 = full). Cracks appear as the vein weakens (not on Guardians).
    function S:SetDamage(frac)
        local stage = (frac > 0.75 and 0) or (frac > 0.5 and 1) or (frac > 0.25 and 2) or 3
        if isGuardian() then stage = 0 end
        for i, c in ipairs(cracks) do c:SetShown(i == stage) end
    end

    function S:SetPick(color)
        head:SetVertexColor(rgb(color))
    end

    function S:SetDrill(level, color, mult)
        drillMult = mult or 1
        if level > 0 then
            bit:SetVertexColor(rgb(color))
            plate:SetVertexColor(rgb(color))
            if drillLevel == 0 then
                drill:Show()
                slide = drillKnown and 0 or 1 -- slide in when bought, not on login
            end
        else
            drill:Hide()
        end
        drillLevel = level
        drillKnown = true
    end

    function S:SetLayerText(text) layerLabel:SetText(text) end

    -- frac = progress through the current level (0..1); cap = this expedition's level cap
    -- (miner-level.md). At the cap the bar is full and gold, distinct from the purple filling bar
    -- (a gold texture variant / shimmer from the artist can replace the tint later).
    function S:SetXP(frac, level, cap)
        if cap and level >= cap then
            xpBar:SetValue(1)
            xpBar:SetStatusBarColor(1.0, 0.78, 0.2)
            levelLabel:SetText(("|cffffcc33Lv %d max|r"):format(level))
        else
            xpBar:SetValue(max(0, min(1, frac)))
            xpBar:SetStatusBarColor(0.75, 0.55, 1.0)
            levelLabel:SetText(cap and ("|cffbb88ffLv %d / %d|r"):format(level, cap) or ("|cffbb88ffLv %d|r"):format(level))
        end
    end

    -- count = clicks charged (nil hides the meter, i.e. Seismic Slam not learned).
    function S:SetSlam(count, total)
        slamCount, slamTotal = count, total
        for i, p in ipairs(pips) do
            if not count or i > total then
                p:Hide()
            else
                p:Show()
                if pipFlash > 0 then p:SetColorTexture(1, 1, 1, 1)
                elseif i <= count then p:SetColorTexture(1, 0.7, 0.2, 1)
                else p:SetColorTexture(0, 0, 0, 0.6) end
            end
        end
    end

    -- Green sparks rise over a Guardian while it heals.
    function S:SetHealing(on) healing = on and true or false end

    function S:Swing(crit)
        if pendingImpact then impact(pendingCrit) end -- rapid clicks: land the previous swing now
        swingHandle:Stop(); swingHead:Stop(); swingGlow:Stop()
        swingHandle:Play(); swingHead:Play(); swingGlow:Play()
        pendingImpact, pendingCrit = 0.13, crit
    end

    -- Seismic Slam: the whole scene shakes, a big spark at the impact point, the pips flash.
    function S:Slam()
        sceneShake, shakeAmp = 0.3, 3
        pipFlash = 0.25
        spawnSpark(PICK_TIP_X, PICK_TIP_Y, 90, 1, 0.6, 0.2, 0.45)
        if slamCount then self:SetSlam(slamCount, slamTotal) end
    end

    -- The current block breaks. A Guardian gets a death animation instead of a plain burst.
    function S:Break()
        if not scene:IsVisible() then return end
        local r, g, b = oreColor()
        if isGuardian() then
            ghostTex:SetTexture(MEDIA .. (look.sprite or "g_wolf"))
            ghostFlash:SetTexture(MEDIA .. (look.sprite or "g_wolf"))
            if look.tint then ghostTex:SetVertexColor(rgb(look.tint)) else ghostTex:SetVertexColor(1, 1, 1) end
            setGuardFrame(ghostTex, guardFrame); setGuardFrame(ghostFlash, guardFrame)
            ghost:SetSize(GUARD_SIZE, GUARD_SIZE)
            ghost:SetAlpha(1)
            ghostFlash:SetAlpha(1)
            ghost:Show()
            dying = 0
            for _ = 1, 20 do
                spawnChip((random() - 0.5) * 70, VEIN_Y + (random() - 0.5) * 60, random() < 0.5 and -1 or 1, r, g, b)
            end
            spawnSpark(0, VEIN_Y, 110, 1, 1, 1, 0.4)
            self:Celebrate(look.color or { 1, 1, 1 })
        else
            for _ = 1, 12 do
                spawnChip((random() - 0.5) * 50, VEIN_Y + (random() - 0.5) * 40, random() < 0.5 and -1 or 1,
                    random() < 0.6 and r or 0.6, random() < 0.6 and g or 0.58, random() < 0.6 and b or 0.55)
            end
            spawnSpark(0, VEIN_Y, 70, r, g, b, 0.3)
        end
        pop = 0
    end

    -- Banners queue up, so a kill, a level-up and a new layer at once all get seen.
    function S:Banner(text, r, g, b)
        if bannerT > 0 then
            if #bannerQueue < 4 then bannerQueue[#bannerQueue + 1] = { text, r, g, b } end
            if bannerT > 1.2 then bannerT = 1.2 end -- hurry the current one along
            return
        end
        showBanner(text, r, g, b)
    end

    function S:Celebrate(color)
        for _ = 1, 6 do
            spawnSpark((random() - 0.5) * 200, (random() - 0.5) * 90, 30 + random() * 20, rgb(color))
        end
    end

    ------------------------------------------------------------------
    -- Gadgets and class effects
    ------------------------------------------------------------------
    local function blastAt(x, y, size, r, g, b)
        spawnBoom(x, y, size, 0.45, r, g, b)
        for _ = 1, 6 do spawnChip(x, y, random() < 0.5 and -1 or 1, 1, 0.6 + random() * 0.3, 0.2) end
        if isGuardian() then flashT = 0.12 end
        shake = 0.15
        sceneShake, shakeAmp = max(sceneShake, 0.2), 2
    end

    -- A stick of Dynamite flies at the vein and goes off. from = "dragon" when the Dragonling threw it.
    function S:Dynamite(from, pyro)
        if not scene:IsVisible() then return end
        local x0, y0 = PICK_TIP_X - 10, PICK_TIP_Y + 10
        if from == "dragon" then x0, y0 = DRAGON_X, DRAGON_Y end
        local x1, y1 = (random() - 0.5) * 30, VEIN_Y + (random() - 0.5) * 30
        local stick = throw(sticks, x0, y0, x1, y1, 0.3, 26, MINE_SIZE, -9, function()
            if pyro then blastAt(x1, y1, VEIN_SIZE * 0.85, 1, 0.55, 0.35)
            else blastAt(x1, y1, VEIN_SIZE / 2) end
        end)
        stick.tex:SetVertexColor(1, 1, 1)
        spawnSpark(x0, y0 + 10, 10, 1, 0.8, 0.3, 0.3) -- the fuse catching
    end

    -- An Explosive Sheep trots in from the right; it goes off when it reaches the vein.
    function S:Sheep(walk, icon)
        if not scene:IsVisible() then return end
        sheep:SetTexture(icon)
        sheep:Show()
        sheepT, sheepLife = 0, walk
    end

    function S:SetDragonling(on, icon)
        on = on and true or false
        if on and not dragonOn then dragon:SetTexture(icon) end
        dragonOn = on
        dragon:SetShown(on)
    end
    function S:DragonHit(crit)
        if not dragonOn or not scene:IsVisible() then return end
        spawnSpark(DRAGON_X - 10, DRAGON_Y - 6, 10, 1, 0.75, 0.3, 0.2)
        spawnSpark(34, VEIN_Y + 18, crit and 26 or 14, 1, 0.85, 0.4, 0.25)
        if isGuardian() then flashT = max(flashT, 0.06) end
    end

    -- A grenade lobbed at the Guardian: a small blast, and its healing stops for a moment.
    function S:Grenade()
        if not scene:IsVisible() then return end
        local x1, y1 = (random() - 0.5) * 30, VEIN_Y + 10
        local ball = throw(balls, PICK_TIP_X - 30, PICK_TIP_Y + 20, x1, y1, 0.5, 40, 7, 0, function()
            blastAt(x1, y1, VEIN_SIZE / 3)
        end)
        ball.tex:SetVertexColor(0.30, 0.32, 0.28)
    end

    -- Seaforium Charge: white flash, then the usual crumble (Break).
    function S:Seaforium()
        if not scene:IsVisible() then return end
        seaT = 0.3
        seaFlash:SetAlpha(1)
        seaFlash:Show()
    end

    function S:SetMines(n)
        shownMines = min(#mines, n or 0)
        for i, m in ipairs(mines) do
            m.tex:SetShown(i <= shownMines)
            m.blink:SetShown(i <= shownMines)
        end
    end

    -- n mines go off. guardian: all of them, 0.1 s apart, at the Guardian. Otherwise one
    -- mine jumps into the Ooze vein. stock = mines stocked before these went off (the floor
    -- row is only redrawn on the next refresh, so it can't be read from shownMines).
    function S:MinesGo(n, guardian, stock)
        if not scene:IsVisible() then return end
        local from = guardian and 1 or max(1, min(#mines, stock or shownMines))
        for k = 0, n - 1 do
            mineQueue[#mineQueue + 1] = { t = k * 0.1, i = min(#mines, from + k) }
        end
        self:SetMines(max(0, (stock or shownMines) - n)) -- the used ones leave the floor now
    end
    local function launchMine(i)
        local x0 = mineX(i)
        local x1, y1 = (random() - 0.5) * 50, VEIN_Y + (random() - 0.5) * 40
        throw(flyMines, x0, FLOOR_Y - 75 + MINE_SIZE / 2, x1, y1, 0.25, 30, MINE_SIZE, 6, function()
            blastAt(x1, y1, VEIN_SIZE / 2)
        end)
    end

    function S:SetBoots(on) boots = on and true or false end
    function S:SetBurning(on) burning = on and true or false end
    function S:SetSieve(level) sieve = level or 0 end
    function S:SetReckless(on) reckless = on and true or false end
    function S:ColdBlood() coldT = 0.6 end

    local fxT = 0
    local function updateGadgetFx(dt)
        fxT = fxT + dt
        beat.update(dt) -- boss beats (defined with the boss methods below)
        -- mine lights
        if shownMines > 0 then
            mineT = mineT + dt
            for i = 1, shownMines do
                mines[i].blink:SetAlpha(max(0, math.sin(mineT * 5 + i * 1.3)) * 0.6)
            end
        end
        -- mines going off
        for k = #mineQueue, 1, -1 do
            local q = mineQueue[k]
            q.t = q.t - dt
            if q.t <= 0 then
                table.remove(mineQueue, k)
                launchMine(q.i)
            end
        end
        -- the sheep walks in, bobbing, and goes off at the vein (1.5x blast)
        if sheepT then
            sheepT = sheepT + dt
            local f = min(1, sheepT / sheepLife)
            local x = 160 - 140 * f
            sheep:ClearAllPoints()
            sheep:SetPoint("BOTTOM", scene, "BOTTOM", x, FLOOR_Y + math.abs(math.sin(sheepT * 14)) * 3)
            if f >= 1 then
                sheepT = nil
                sheep:Hide()
                blastAt(20, VEIN_Y - 20, VEIN_SIZE * 0.75)
            end
        end
        -- the dragonling hovers by the vein
        if dragonOn then
            dragonT = dragonT + dt
            dragon:ClearAllPoints()
            dragon:SetPoint("CENTER", fx, "CENTER", DRAGON_X, DRAGON_Y + math.sin(dragonT * 3) * 3)
        end
        -- Seaforium flash: two quick pulses
        if seaT > 0 then
            seaT = seaT - dt
            if seaT <= 0 then seaFlash:Hide()
            else seaFlash:SetAlpha((seaT > 0.2 or seaT < 0.12) and min(1, seaT / 0.12) or 0.1) end
        end
        -- Rocket Boots: a little flame under the pick while travelling
        if boots then
            bootsAcc = bootsAcc + dt
            if bootsAcc >= 0.08 then
                bootsAcc = 0
                spawnSpark(-102 + (random() - 0.5) * 6, -46, 9 + random() * 4, 1, 0.5 + random() * 0.3, 0.1, 0.25, -40)
            end
        end
        -- Ignite: flames licking up the vein
        if burning then
            burnAcc = burnAcc + dt
            if burnAcc >= 0.12 then
                burnAcc = 0
                spawnSpark((random() - 0.5) * 60, VEIN_Y - 20 + random() * 30, 12 + random() * 8, 1, 0.45, 0.1, 0.5, 35)
            end
        end
        -- pick glow
        if coldT > 0 then coldT = coldT - dt end
        if coldT > 0 then
            headGlow:SetVertexColor(0.45, 0.75, 1)
            headGlow:SetAlpha(min(1, coldT / 0.3))
            headGlow:Show()
        elseif reckless then
            headGlow:SetVertexColor(1, 0.2, 0.1)
            headGlow:SetAlpha(0.5 + 0.3 * math.sin(fxT * 8))
            headGlow:Show()
        else
            headGlow:Hide()
        end
    end

    ------------------------------------------------------------------
    -- The lift: a cage on a rope at the left edge of the cave, shown while parked. A ride
    -- slides it up or down (1 s) while the old layer's wall fades into the new one.
    -- lift_cage.tga is 32x32 art (x4): drawn 1:1 at 32x32 so its pixels match the scene.
    ------------------------------------------------------------------
    local lift = { parked = false, t = nil, life = 1, up = false }
    do
        local CAGE, CAGE_X, REST_Y = 32, 6, FLOOR_Y + 4 -- cage bottom sits just above the floor
        lift.layer = CreateFrame("Frame", nil, scene)
        lift.layer:SetAllPoints()
        lift.layer:SetFrameLevel(vein:GetFrameLevel() + 3)
        -- the cage's own rope only covers its texture: a line from the scene top keeps it endless
        lift.rope = lift.layer:CreateTexture(nil, "ARTWORK", nil, 0)
        lift.rope:SetColorTexture(168 / 255, 138 / 255, 88 / 255, 1)
        lift.rope:SetWidth(2)
        lift.cage = lift.layer:CreateTexture(nil, "ARTWORK", nil, 1)
        lift.cage:SetSize(CAGE, CAGE)
        lift.cage:SetTexture(MEDIA .. "lift_cage") -- if the file is missing it just draws nothing
        lift.layer:Hide()
        -- the old wall, faded out over the ride (above the wall, below the floor shade)
        lift.oldWall = scene:CreateTexture(nil, "BACKGROUND", nil, 1)
        lift.oldWall:SetAllPoints()
        lift.oldWall:SetTexture(MEDIA .. "wall")
        lift.oldWall:Hide()
        floorShade:SetDrawLayer("BACKGROUND", 2)
        -- a parked gallery reads as worked-out: the wall a little dimmer
        lift.dim = scene:CreateTexture(nil, "BACKGROUND", nil, 2)
        lift.dim:SetAllPoints()
        lift.dim:SetColorTexture(0, 0, 0, 0.18)
        lift.dim:Hide()
        -- y = cage bottom above the scene bottom
        function lift.place(y)
            lift.cage:ClearAllPoints()
            lift.cage:SetPoint("BOTTOMLEFT", scene, "BOTTOMLEFT", CAGE_X, y)
            lift.rope:ClearAllPoints()
            lift.rope:SetPoint("TOP", scene, "TOPLEFT", CAGE_X + CAGE / 2, 0)
            local h = H - y - CAGE + 2
            if h > 0 then lift.rope:SetHeight(h); lift.rope:Show() else lift.rope:Hide() end
        end
        lift.place(REST_Y)
        function lift.update(dt)
            if not lift.t then return end
            lift.t = lift.t + dt
            local f = min(1, lift.t / lift.life)
            local function ss(x) return x * x * (3 - 2 * x) end -- smoothstep
            local top = H + 4
            local y
            local alpha = 1
            if lift.up then
                -- up: out of the top over the first half, then the new stop's cage comes down to rest
                if f < 0.5 then y = REST_Y + (top - REST_Y) * ss(f * 2)
                else y = top + (REST_Y - top) * ss((f - 0.5) * 2) end
            elseif lift.parked then
                y = top + (REST_Y - top) * ss(f) -- down to another stop: drops in from the top
            else
                -- down to the frontier: the cage sinks through the floor and fades out
                y = REST_Y - (CAGE + REST_Y) * ss(f)
                alpha = 1 - ss(f)
            end
            lift.place(y)
            lift.layer:SetAlpha(alpha)
            lift.oldWall:SetAlpha(1 - ss(f))
            if f >= 1 then
                lift.t = nil
                lift.oldWall:Hide()
                lift.place(REST_Y)
                lift.layer:SetAlpha(1)
                lift.layer:SetShown(lift.parked)
            end
        end
    end

    ------------------------------------------------------------------
    -- Guardian Seal: a cracked barrier across the bottom of the vein, tinted in the Guardian's
    -- colour (art 64x16, drawn 4:1 and centred on the shaft). It crumbles when the seal breaks.
    ------------------------------------------------------------------
    local seal = { color = nil, t = nil }
    do
        local SW = VEIN_SIZE + 16
        seal.layer = CreateFrame("Frame", nil, scene)
        seal.layer:SetAllPoints()
        seal.layer:SetFrameLevel(vein:GetFrameLevel() + 3)
        seal.tex = seal.layer:CreateTexture(nil, "ARTWORK")
        seal.tex:SetSize(SW, SW / 4)
        seal.tex:SetTexCoord(0, 1, 0, 1)
        seal.y = VEIN_Y - VEIN_SIZE / 2 + SW / 8 -- along the bottom edge of the vein
        seal.tex:SetPoint("CENTER", scene, "CENTER", 0, seal.y)
        seal.layer:Hide()
        function seal.update(dt)
            if not seal.t then return end
            seal.t = seal.t + dt
            local f = min(1, seal.t / 0.5)
            seal.tex:SetAlpha(1 - f)
            seal.tex:ClearAllPoints()
            seal.tex:SetPoint("CENTER", scene, "CENTER", 0, seal.y - 6 * f)
            if f >= 1 then
                seal.t = nil
                seal.layer:Hide()
            end
        end
    end
    -- color = the sealing Guardian's colour, nil = no seal here.
    function S:SetSeal(color)
        if seal.t then return end -- let a crumble finish
        if not color then seal.layer:Hide(); seal.color = nil; return end
        if seal.color ~= color then
            seal.color = color
            seal.tex:SetTexture(MEDIA .. "seal_barrier")
            seal.tex:SetVertexColor(rgb(color))
        end
        seal.tex:SetAlpha(1)
        seal.tex:ClearAllPoints()
        seal.tex:SetPoint("CENTER", scene, "CENTER", 0, seal.y)
        seal.layer:Show()
    end
    -- The seal breaks: the barrier swaps to its crumble art, slides down and fades, chips fly.
    function S:SealBreak()
        if not scene:IsVisible() or not seal.color then return end
        local c = seal.color
        seal.tex:SetTexture(MEDIA .. "seal_crumble")
        seal.tex:SetVertexColor(rgb(c))
        seal.layer:Show()
        seal.t = 0
        seal.color = nil
        for _ = 1, 14 do
            spawnChip((random() - 0.5) * VEIN_SIZE, seal.y, random() < 0.5 and -1 or 1, rgb(c))
        end
        sceneShake, shakeAmp = max(sceneShake, 0.25), 3
    end

    ------------------------------------------------------------------
    -- Boss beats (guardian-pacing.md)
    ------------------------------------------------------------------
    -- A boss is summoned: call right after SetLook. Heavier landing, a moment of darkness.
    function S:BossIntro()
        heavy = true
        beat.vignetteT = 0.3
        beat.vignette:SetAlpha(0.55)
        beat.vignette:Show()
    end
    -- Stagger: knocked back, a full white flash, a shake, chips in its colour.
    function S:Stagger(color)
        if not scene:IsVisible() or not isGuardian() then return end
        knockT = 0.3
        flashT = max(flashT, 0.15)
        sceneShake, shakeAmp = max(sceneShake, 0.3), 3
        local r, g, b = rgb(color or { 1, 1, 1 })
        for _ = 1, 14 do
            spawnChip((random() - 0.5) * 60, VEIN_Y + (random() - 0.5) * 50, random() < 0.5 and -1 or 1, r, g, b)
        end
        spawnSpark(0, VEIN_Y, 90, 1, 1, 1, 0.3)
    end
    -- A sleeping Guardian behind its seal (sprite = media file name, nil = none).
    function S:SetSleeper(sprite)
        if sprite == beat.sprite then return end
        beat.sprite = sprite
        if not sprite then beat.sleeper:Hide(); return end
        beat.sleeper:SetTexture(MEDIA .. sprite)
        beat.sleeper:Show()
    end
    -- called by updateGadgetFx every frame
    function beat.update(dt)
        if beat.vignetteT > 0 then
            beat.vignetteT = beat.vignetteT - dt
            if beat.vignetteT <= 0 then beat.vignette:Hide() else beat.vignette:SetAlpha(0.55 * beat.vignetteT / 0.3) end
        end
        -- the sleeping Guardian: a slow breath, and a pale "z" spark now and then
        if beat.sprite then
            beat.sleeperT = beat.sleeperT + dt
            beat.sleeper:ClearAllPoints()
            beat.sleeper:SetPoint("CENTER", scene, "CENTER", 0, VEIN_Y + 16 + math.sin(beat.sleeperT * 1.2) * 2)
            beat.sleeperZ = beat.sleeperZ + dt
            if beat.sleeperZ >= 1.6 then
                beat.sleeperZ = 0
                spawnSpark(30 + random() * 12, VEIN_Y + 58, 9 + random() * 4, 0.7, 0.75, 1, 1.2, 14)
            end
        end
    end
    -- Hardened rock: color = the colour of the Guardian whose seal is above (nil = not hardened).
    -- worn: rock an earlier expedition dug (Worn Shafts) - the overlay fades to a hint.
    function S:SetHardened(color, worn)
        if not color then hardened:Hide(); return end
        hardened:SetVertexColor(rgb(color))
        hardened:SetAlpha(worn and 0.12 or 0.35)
        hardened:Show()
    end

    -- parked: show the cage at rest and dim the wall.
    function S:SetLift(parked)
        parked = parked and true or false
        lift.dim:SetShown(parked)
        if lift.parked == parked then return end
        lift.parked = parked
        if not lift.t then lift.layer:SetShown(parked) end
    end
    -- A ride: up = toward the surface. oldWall = the old layer's wall tint, life = seconds.
    function S:LiftRide(up, oldWall, life)
        if not scene:IsVisible() then return end
        lift.up, lift.t, lift.life = up and true or false, 0, life or 1
        lift.oldWall:SetVertexColor(rgb(oldWall))
        lift.oldWall:SetAlpha(1)
        lift.oldWall:Show()
        lift.layer:Show()
    end

    ------------------------------------------------------------------
    -- Animation loop (only runs while the window is visible)
    ------------------------------------------------------------------
    local function updateGuardian(dt, sx, sy)
        guardT = guardT + dt
        local frame = floor(guardT / 0.5) % 2
        if frame ~= guardFrame then
            guardFrame = frame
            setGuardFrame(gTex, frame); setGuardFrame(gFlash, frame)
        end
        local bob = math.sin(guardT * 2.4) * 2
        local drop = 0
        if spawn < 1 then
            spawn = min(1, spawn + dt / 0.3)
            drop = (heavy and 10 or 6) * (1 - spawn)
            guard:SetAlpha(spawn)
            if spawn >= 1 then
                sceneShake, shakeAmp = max(sceneShake, heavy and 0.4 or 0.2), heavy and 4 or 3
                heavy = false
            end
        end
        -- Stagger: knocked back (away from the pick) 4 px, easing home over 0.3 s
        local knock = 0
        if knockT > 0 then
            knockT = max(0, knockT - dt)
            knock = 4 * knockT / 0.3
        end
        guard:SetPoint("CENTER", sx + knock, VEIN_Y + bob + drop + sy)

        -- hit flashes: every pick impact, and the drill at most every 0.3 s
        if drillLevel > 0 and slide >= 1 then
            drillFlashAcc = drillFlashAcc + dt
            if drillFlashAcc >= 0.3 then drillFlashAcc = 0; flashT = max(flashT, 0.08) end
        end
        if flashT > 0 then
            flashT = flashT - dt
            gFlash:SetAlpha(knockT > 0 and 1 or 0.7)
            gFlash:Show()
        else
            gFlash:Hide()
        end

        if healing then
            healAcc = healAcc + dt
            if healAcc >= 1 then
                healAcc = 0
                spawnSpark((random() - 0.5) * 50, VEIN_Y + (random() - 0.5) * 40, 16, 0.4, 1, 0.4, 0.9, 30)
            end
        end
    end

    scene:SetScript("OnUpdate", function(_, dt)
        if dt > 0.1 then dt = 0.1 end

        if pendingImpact then
            pendingImpact = pendingImpact - dt
            if pendingImpact <= 0 then pendingImpact = nil; impact(pendingCrit) end
        end

        -- whole-scene shake moves everything in front of the wall
        local sx, sy = 0, 0
        if sceneShake > 0 then
            sceneShake = sceneShake - dt
            sx, sy = random(-shakeAmp, shakeAmp), random(-shakeAmp, shakeAmp)
        end
        pick:SetPoint("BOTTOMLEFT", scene, "CENTER", PICK_TIP_X - PICK_SIZE * 0.87 + sx, PICK_TIP_Y - PICK_SIZE * 0.53 + sy)

        -- vein: shake when hit, pop in when new
        local ox, oy = sx, sy
        if shake > 0 then
            shake = shake - dt
            ox, oy = ox + random(-2, 2), oy + random(-2, 2)
        end
        vein:SetPoint("CENTER", ox, VEIN_Y + oy)
        if pop < 1 then
            pop = min(1, pop + dt / 0.18)
            local s = 0.55 + 0.45 * pop
            vein:SetSize(VEIN_SIZE * s, VEIN_SIZE * s)
            vein:SetAlpha(pop)
        end

        if isGuardian() then updateGuardian(dt, ox, oy) end

        -- death: white flash, then grow to 115% while fading out over 0.6 s
        if dying < 1 then
            dying = min(1, dying + dt / 0.6)
            local s = 1 + 0.15 * dying
            ghost:SetSize(GUARD_SIZE * s, GUARD_SIZE * s)
            ghost:SetAlpha(1 - dying)
            ghostFlash:SetAlpha(max(0, 1 - dying * 4))
            if dying >= 1 then ghost:Hide() end
        end

        if pipFlash > 0 then
            pipFlash = pipFlash - dt
            if pipFlash <= 0 and slamCount then S:SetSlam(slamCount, slamTotal) end
        end

        -- drill: slide in, spin the bit, shake, throw chips and smoke
        if drillLevel > 0 then
            if slide < 1 then slide = min(1, slide + dt / 0.6) end
            local ease = 1 - (1 - slide) ^ 3
            local offset = (1 - ease) * DRILL_HIDDEN_OFFSET

            bitT = bitT + dt * 10 * drillMult
            local frame = floor(bitT) % 4
            bit:SetTexCoord(frame * 0.25, (frame + 1) * 0.25, 0, 1)

            jitterT = jitterT + dt
            if jitterT > 0.03 then
                jitterT = 0
                jx, jy = (random() - 0.5) * 1.6 * drillMult, (random() - 0.5) * 1.6 * drillMult
            end
            drill:ClearAllPoints()
            drill:SetPoint("LEFT", scene, "CENTER", DRILL_TIP_X - 3 + offset + jx + sx, DRILL_TIP_Y + jy + sy)

            if slide >= 1 then
                chipAcc = chipAcc + dt * 3 * drillMult
                local r, g, b = oreColor()
                while chipAcc >= 1 do
                    chipAcc = chipAcc - 1
                    spawnChip(DRILL_TIP_X, DRILL_TIP_Y, 1, r, g, b)
                end
                smokeAcc = smokeAcc + dt * drillMult
                if smokeAcc > 0.7 then
                    smokeAcc = 0
                    -- exhaust pipe on top of the drill body
                    spawnSmoke(DRILL_TIP_X - 3 + DRILL_H - 4 + DRILL_H * 0.85, DRILL_TIP_Y + DRILL_H * 0.4)
                end
            end
        end

        -- twinkles on gem pockets and rare veins
        if look and (look.kind == "gem" or look.kind == "rare") then
            twinkle = twinkle + dt
            if twinkle > 0.45 / (1 + 0.15 * sieve) then
                twinkle = 0
                local r, g, b = oreColor()
                spawnSpark((random() - 0.5) * 60, VEIN_Y + (random() - 0.5) * 50, 14 + 1.5 * sieve + random() * 10, r, g, b, 0.5)
            end
        end

        if bannerT > 0 then
            bannerT = bannerT - dt
            if bannerT <= 0 then
                banner:Hide()
                local nextBanner = table.remove(bannerQueue, 1)
                if nextBanner then showBanner(nextBanner[1], nextBanner[2], nextBanner[3], nextBanner[4]) end
            elseif bannerT < 0.8 then
                banner:SetAlpha(bannerT / 0.8)
            end
        end

        updateGadgetFx(dt)
        lift.update(dt)
        seal.update(dt)
        updateParticles(dt)
    end)

    return S
end

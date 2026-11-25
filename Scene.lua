-- Scene.lua: the animated mining scene (vein, pickaxe, drill, particles).
-- Stonedeep.lua creates it with ns.CreateScene(parent) and drives it with the methods below.
-- Textures live in media\ and are made by tools\make-art.js.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
local random, floor, min, max = math.random, math.floor, math.min, math.max

local W, H = 300, 150
local VEIN_SIZE = 112
local VEIN_Y = -12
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
    local swingHandle, swingHead = swingAnim(handle), swingAnim(head)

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
    local sparks = pool(10, "spark", "ADD")

    local banner = fx:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    banner:SetPoint("TOP", 0, -10)
    banner:SetShadowOffset(1, -1)
    banner:Hide()

    local layerLabel = fx:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    layerLabel:SetPoint("TOPLEFT", 7, -6)
    layerLabel:SetShadowOffset(1, -1)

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

    local function spawnSpark(x, y, size, r, g, b, life)
        local s = sparks:next()
        s.x, s.y, s.size = x, y, size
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
    end

    ------------------------------------------------------------------
    -- State
    ------------------------------------------------------------------
    local look            -- current block look (colors, kind)
    local shake = 0       -- vein shake time left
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

    local function oreColor()
        if not look then return 0.8, 0.8, 0.8 end
        if look.kind == "gem" then return rgb(look.gemColor) end
        return rgb(look.oreColor)
    end

    local function impact(crit)
        shake = crit and 0.18 or 0.1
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

    ------------------------------------------------------------------
    -- Public methods
    ------------------------------------------------------------------
    -- look = { kind, oreColor, gemColor, rockTint, wallTint }
    function S:SetLook(l)
        look = l
        rock:SetVertexColor(rgb(l.rockTint))
        wall:SetVertexColor(rgb(l.wallTint))
        if l.kind == "gem" then
            ore:Hide(); gem:Show(); gem:SetVertexColor(rgb(l.gemColor))
        else
            gem:Hide(); ore:Show(); ore:SetVertexColor(rgb(l.oreColor))
        end
        ooze:SetShown(l.kind == "ooze")
    end

    -- frac = HP left (1 = full). Cracks appear as the vein weakens.
    function S:SetDamage(frac)
        local stage = (frac > 0.75 and 0) or (frac > 0.5 and 1) or (frac > 0.25 and 2) or 3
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

    function S:Swing(crit)
        if pendingImpact then impact(pendingCrit) end -- rapid clicks: land the previous swing now
        swingHandle:Stop(); swingHead:Stop()
        swingHandle:Play(); swingHead:Play()
        pendingImpact, pendingCrit = 0.13, crit
    end

    function S:Break()
        if not scene:IsVisible() then return end
        local r, g, b = oreColor()
        for _ = 1, 12 do
            spawnChip((random() - 0.5) * 50, VEIN_Y + (random() - 0.5) * 40, random() < 0.5 and -1 or 1,
                random() < 0.6 and r or 0.6, random() < 0.6 and g or 0.58, random() < 0.6 and b or 0.55)
        end
        spawnSpark(0, VEIN_Y, 70, r, g, b, 0.3)
        pop = 0
    end

    function S:Banner(text, r, g, b)
        banner:SetText(text)
        banner:SetTextColor(r or 1, g or 0.82, b or 0)
        banner:SetAlpha(1)
        banner:Show()
        bannerT = 2.5
    end

    function S:Celebrate(color)
        for _ = 1, 6 do
            spawnSpark((random() - 0.5) * 200, (random() - 0.5) * 90, 30 + random() * 20, rgb(color))
        end
    end

    ------------------------------------------------------------------
    -- Animation loop (only runs while the window is visible)
    ------------------------------------------------------------------
    scene:SetScript("OnUpdate", function(_, dt)
        if dt > 0.1 then dt = 0.1 end

        if pendingImpact then
            pendingImpact = pendingImpact - dt
            if pendingImpact <= 0 then pendingImpact = nil; impact(pendingCrit) end
        end

        -- vein: shake when hit, pop in when new
        local ox, oy = 0, 0
        if shake > 0 then
            shake = shake - dt
            ox, oy = random(-2, 2), random(-2, 2)
        end
        vein:SetPoint("CENTER", ox, VEIN_Y + oy)
        if pop < 1 then
            pop = min(1, pop + dt / 0.18)
            local s = 0.55 + 0.45 * pop
            vein:SetSize(VEIN_SIZE * s, VEIN_SIZE * s)
            vein:SetAlpha(pop)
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
            drill:SetPoint("LEFT", scene, "CENTER", DRILL_TIP_X - 3 + offset + jx, DRILL_TIP_Y + jy)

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
            if twinkle > 0.45 then
                twinkle = 0
                local r, g, b = oreColor()
                spawnSpark((random() - 0.5) * 60, VEIN_Y + (random() - 0.5) * 50, 14 + random() * 10, r, g, b, 0.5)
            end
        end

        if bannerT > 0 then
            bannerT = bannerT - dt
            if bannerT <= 0 then banner:Hide() elseif bannerT < 0.8 then banner:SetAlpha(bannerT / 0.8) end
        end

        updateParticles(dt)
    end)

    return S
end

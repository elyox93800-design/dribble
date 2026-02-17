-- ============================
-- SPAWN BALLON AVEC P
-- ============================

local lastPPress = 0

hook.Add("Think", "SpawnBallP", function()
    if input.IsKeyDown(KEY_P) and CurTime() - lastPPress > 0.5 then
        lastPPress = CurTime()
        RunConsoleCommand("spawn_football")
    end
end)

-- ============================
-- BLOQUER LE SAUT AVEC LE SWEP PIEDS (sauf en noclip)
-- ============================

currentWeaponID = 0  -- Variable GLOBALE (sans "local")

-- Recevoir l'ID du weapon depuis le serveur
net.Receive("FootballWeaponID", function()
    currentWeaponID = net.ReadUInt(8)
    print("🎮 [WEAPON] ID reçu:", currentWeaponID)  -- Debug
end)

hook.Add("CreateMove", "FootballBlockJump", function(cmd)
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    if ply:GetMoveType() == MOVETYPE_NOCLIP then return end

    local buttons = cmd:GetButtons()

    -- Bloquer le saut avec le SWEP pieds (ID 3)
    if currentWeaponID == 3 then
        if bit.band(buttons, IN_JUMP) ~= 0 then
            buttons = bit.band(buttons, bit.bnot(IN_JUMP))
            cmd:SetUpMove(0)
        end
    end

    -- LE SPRINT ARRIÈRE N'EST PLUS BLOQUÉ ICI
    -- Cela permet au personnage de courir à pleine vitesse même en reculant
    cmd:SetButtons(buttons)
end)

-- ============================
-- HUD
-- ============================

hook.Add("HUDPaint", "FootballControls", function()
    draw.SimpleText("Clic Droit : Passe | Clic Gauche : Tir", "DermaDefault", 20, ScrH() - 80, Color(255, 255, 255))
    draw.SimpleText("P : Spawn ballon",                        "DermaDefault", 20, ScrH() - 60, Color(255, 255, 255))
    draw.SimpleText("Approche-toi pour dribbler",              "DermaDefault", 20, ScrH() - 40, Color(255, 255, 255))
end)

-- ============================
-- CERCLE SOUS LE JOUEUR QUAND IL A LA BALLE
-- Avec apparition/disparition en douceur (Lerp)
-- + Taille qui grandit/rétrécit
-- ============================

local circleMat = Material("effects/select_ring")
local circleAlpha = 0    -- Opacité actuelle (0 à 1)
local circleScale = 0    -- Échelle actuelle (0 à 1)

hook.Add("PostDrawTranslucentRenderables", "DrawBallPossessionCircle", function()
    local ply = LocalPlayer()
    local hasBall = IsValid(ply) and IsValid(ply.DribblingBall)
    
    -- Lerp de l'opacité et de la taille
    local targetValue = hasBall and 1 or 0
    circleAlpha = Lerp(FrameTime() * 6, circleAlpha, targetValue)
    circleScale = Lerp(FrameTime() * 3, circleScale, targetValue)  -- Plus rapide pour la taille
    
    -- Ne rien dessiner si complètement transparent
    if circleAlpha < 0.01 then return end
    
    -- Position du cercle (au sol sous le joueur)
    local pos = ply:GetPos()
    local traceDown = util.TraceLine({
        start = pos,
        endpos = pos - Vector(0, 0, 100),
        filter = ply
    })
    
    local circlePos = traceDown.Hit and traceDown.HitPos or pos
    circlePos = circlePos + Vector(0, 0, 2)
    
    -- Animation de pulsation
    local pulse = math.sin(CurTime() * 3) * 0.05 + 1
    local baseRadius = 35
    local radius = baseRadius * pulse * circleScale  -- Applique le scale lerp
    
    -- Couleur avec opacité lerpée
    local baseAlpha = 180 * pulse
    local finalAlpha = baseAlpha * circleAlpha
    local col = Color(255, 200, 50, finalAlpha)
    
    -- Dessiner le cercle
    render.SetMaterial(circleMat)
    render.DrawQuadEasy(
        circlePos,
        Vector(0, 0, 1),
        radius * 2,
        radius * 2,
        col,
        0
    )
end)
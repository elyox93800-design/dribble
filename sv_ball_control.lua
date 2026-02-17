-- ========================================
-- SYSTÈME DE BALLON DE FOOTBALL
-- Version SMOOTH - Transitions fluides (CORRIGÉ)
-- ========================================

local playerWeapons = {}

util.AddNetworkString("FootballWeaponID")

net.Receive("PlayerWeaponSelected", function(len, ply)
    local weaponID = net.ReadUInt(8)
    playerWeapons[ply] = weaponID

    net.Start("FootballWeaponID")
    net.WriteUInt(weaponID, 8)
    net.Send(ply)

    if weaponID ~= 3 then
        if IsValid(ply.DribblingBall) then
            local ball = ply.DribblingBall
            ball.IsDribbled = false
            
            local phys = ball:GetPhysicsObject()
            if IsValid(phys) then
                phys:EnableMotion(true)
                phys:Wake()
            end
            ply.DribblingBall = nil
        end
    end
end)

-- ============================
-- ⚙️ CONFIGURATIONS
-- ============================

local DRIBBLE_CONFIG = {
    idle = { forward = 20, lateral = 0 },
    walk = { forward_front = 50, forward_back = 5, forward_side = 13, lateral_side = 30 },
    run = { forward_front = 80, forward_back = 2, forward_side = 13, lateral_side = 60 },
    sprint = { forward_front = 110, forward_back = -110, forward_side = 0, lateral_side = 110 },
}

local SMOOTH_CONFIG = {
    lerpSpeed = 25,
    velocityInfluence = 0.7,
    minVelocityThreshold = 50,
}

local PICKUP_CONFIG = {
    maxDistance = 50,
    maxAngle = 90,
}

local BALL_MODEL = "models/props_phx/misc/soccerball.mdl"
local BALL_SCALE = 0.7
local BALL_MASS = 0.45
local BALL_ELASTICITY = 1.1
local BALL_FRICTION = 1

-- ============================
-- PROPRIÉTÉS DU BALLON
-- ============================

function SpawnFootball(pos)
    local ball = ents.Create("prop_physics")
    if not IsValid(ball) then return end
    
    ball:SetModel(BALL_MODEL)
    ball:SetPos(pos)
    ball:SetAngles(Angle(0, 0, 0))
    ball:Spawn()
    ball:Activate()
    
    ball:SetModelScale(BALL_SCALE, 0)
    ball:PhysicsInit(SOLID_VPHYSICS)
    
    local phys = ball:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(BALL_MASS)
        phys:EnableGravity(true)
        phys:EnableMotion(true)
        phys:EnableDrag(false)
        phys:Wake()
        phys:SetMaterial("rubber")
    end
    
    ball:SetElasticity(BALL_ELASTICITY)
    ball:SetFriction(BALL_FRICTION)
    ball.IsFootball = true
    ball.IsDribbled = false
    ball.LastKickTime = 0 -- Initialisation du cooldown
    ball:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    
    util.SpriteTrail(ball, 0, Color(255, 255, 255, 100), false, 12, 0, 0.1, 1 / 60, "trails/smoke")
    
    return ball
end

-- ============================
-- REBONDS & PHYSIQUE
-- ============================

hook.Add("PhysicsCollide", "FootballBounce", function(data, phys)
    local ent = data.HitEntity
    if not IsValid(ent) or not ent.IsFootball or ent.IsDribbled then return end
    
    local physObj = ent:GetPhysicsObject()
    if not IsValid(physObj) then return end
    
    timer.Simple(0, function()
        if not IsValid(ent) or not IsValid(physObj) then return end
        local vel = physObj:GetVelocity()
        local speed = vel:Length()
        
        if vel.z < -50 then
            local newVel = Vector(vel.x * 0.95, vel.y * 0.95, -vel.z * 0.85)
            physObj:SetVelocity(newVel)
            if speed > 100 then
                ent:EmitSound("Rubber.BulletImpact", 75, math.random(95, 105))
            end
        end
    end)
end)

hook.Add("Think", "FootballContinuousBounce", function()
    for _, ball in ipairs(ents.FindByClass("prop_physics")) do
        if ball.IsFootball and not ball.IsDribbled then
            local phys = ball:GetPhysicsObject()
            if IsValid(phys) then
                local vel = phys:GetVelocity()
                local tr = util.TraceLine({
                    start = ball:GetPos(),
                    endpos = ball:GetPos() - Vector(0, 0, 20),
                    filter = ball
                })
                
                if tr.Hit and vel.z < -20 then
                    local bounceForce = -vel.z * 0.85
                    phys:SetVelocity(Vector(vel.x, vel.y, bounceForce))
                    if math.abs(vel.z) > 100 then
                        ball:EmitSound("Rubber.BulletImpact", 70, math.random(95, 105))
                    end
                end
            end
        end
    end
end)

-- ============================
-- TIR (LOGIQUE DU CÔNE)
-- ============================

hook.Add("KeyPress", "KickFootball", function(ply, key)
    if key == IN_USE or key == IN_ATTACK then
        local trace = ply:GetEyeTrace()
        local ball = trace.Entity
        
        -- On vérifie d'abord si c'est bien un ballon et s'il est à portée
        if IsValid(ball) and ball.IsFootball and trace.HitPos:Distance(ply:GetPos()) < 120 then
            
            -- ==========================================================
            -- 🚨 RESTRICTION DU CÔNE DE TIR (VÉRIFICATION AVANT TIR)
            -- ==========================================================
            local pForward = ply:GetForward()
            pForward.z = 0
            pForward:Normalize()

            local toBall = (ball:GetPos() - ply:GetPos()):GetNormalized()
            toBall.z = 0
            toBall:Normalize()

            local dot = pForward:Dot(toBall)
            local angleToBall = math.deg(math.acos(math.Clamp(dot, -1, 1)))

            -- Si le ballon n'est pas dans un cône de 45° (22.5° de chaque côté) devant nous, on stop.
            if angleToBall > 22.5 then 
                return 
            end
            -- ==========================================================

            local phys = ball:GetPhysicsObject()
            if IsValid(phys) then
                -- Direction du corps
                local moveVel = ply:GetVelocity()
                local bodyDir = ply:GetForward()
                if moveVel:Length2D() > 50 then
                    bodyDir = moveVel:GetNormalized()
                end
                bodyDir.z = 0
                
                -- Calcul du cône de 45° pour la trajectoire
                local bodyYaw = bodyDir:Angle().y
                local aimYaw = ply:GetAimVector():Angle().y
                local diff = math.NormalizeAngle(aimYaw - bodyYaw)
                
                local limit = 22.5 
                local finalYaw = bodyYaw + math.Clamp(diff, -limit, limit)

                local finalKickDir = Angle(ply:GetAimVector():Angle().p, finalYaw, 0):Forward()
                
                -- Libération
                ball.IsDribbled = false
                ball.LastKickTime = CurTime()
                ply.DribblingBall = nil 

                local kickForce = 900
                local upForce = 180
                
                phys:SetVelocity(finalKickDir * kickForce + Vector(0, 0, upForce))
                phys:AddAngleVelocity(Vector(math.random(-500, 500), math.random(-500, 500), 0))
                ball:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", 80, math.random(95, 105))
            end
        end
    end
end)

concommand.Add("spawn_football", function(ply, cmd, args)
    if not IsValid(ply) then return end
    local pos = ply:GetEyeTrace().HitPos + Vector(0, 0, 20)
    local ball = SpawnFootball(pos)
    if IsValid(ball) then ply:ChatPrint("⚽ Ballon spawné!") end
end)

-- ============================
-- SYSTÈME DE DRIBBLE FLUIDE
-- ============================

hook.Add("Think", "FootballDribble", function()
    for _, ply in ipairs(player.GetAll()) do
        if playerWeapons[ply] == 3 then
            -- ============================
            -- 1. RECHERCHE / RÉCUPÉRATION (Ton code)
            -- ============================
            if not IsValid(ply.DribblingBall) then
                local closestBall = nil
                local closestDist = PICKUP_CONFIG.maxDistance
                for _, ball in ipairs(ents.FindByClass("prop_physics")) do
                    if ball.IsFootball and (CurTime() > (ball.LastKickTime or 0) + 0.5) then
                        local isTakenByOther = false
                        for _, otherPly in ipairs(player.GetAll()) do
                            if otherPly ~= ply and IsValid(otherPly.DribblingBall) and otherPly.DribblingBall == ball then
                                isTakenByOther = true
                                break
                            end
                        end
                        if not isTakenByOther then
                            local dist = ball:GetPos():Distance(ply:GetPos())
                            if dist < closestDist then
                                local toBall = (ball:GetPos() - ply:GetPos()):GetNormalized()
                                local playerForward = ply:GetForward()
                                playerForward.z = 0; playerForward:Normalize()
                                toBall.z = 0; toBall:Normalize()
                                local dotProduct = toBall:Dot(playerForward)
                                local angle = math.deg(math.acos(math.Clamp(dotProduct, -1, 1)))
                                if angle <= PICKUP_CONFIG.maxAngle then
                                    closestBall = ball
                                    closestDist = dist
                                end
                            end
                        end
                    end
                end
                if IsValid(closestBall) then
                    ply.DribblingBall = closestBall
                    closestBall.IsDribbled = true
                end
            end
            
            -- ============================
            -- 2. LOGIQUE DE MOUVEMENT
            -- ============================
            local ball = ply.DribblingBall
            if IsValid(ball) then
                local phys = ball:GetPhysicsObject()
                if IsValid(phys) then
                    local playerPos = ply:GetPos()
                    local forward = ply:GetForward()
                    local right = ply:GetRight()
                    
                    local isMovingForward = ply:KeyDown(IN_FORWARD)
                    local isMovingBack = ply:KeyDown(IN_BACK)
                    local isMovingLeft = ply:KeyDown(IN_MOVELEFT)
                    local isMovingRight = ply:KeyDown(IN_MOVERIGHT)
                    local isChargingShot = ply:KeyDown(IN_ATTACK)

                    if isMovingForward and isMovingBack then isMovingForward = false isMovingBack = false end
                    if isMovingLeft and isMovingRight then isMovingLeft = false isMovingRight = false end
                    
                    local isMoving = isMovingForward or isMovingBack or isMovingLeft or isMovingRight
                    local isWalking = ply:KeyDown(IN_WALK)
                    local isSprinting = ply:KeyDown(IN_SPEED) -- On laisse le sprint libre
                    
                    local config
                    if not isMoving then config = DRIBBLE_CONFIG.idle
                    elseif isWalking then config = DRIBBLE_CONFIG.walk
                    elseif isSprinting then config = DRIBBLE_CONFIG.sprint
                    else config = DRIBBLE_CONFIG.run end
                    
                    local playerVelocity = ply:GetVelocity()
                    local playerSpeed = playerVelocity:Length()
                    local expectedSpeed = isSprinting and 520 or (isWalking and 150 or 320)
                    local speedRatio = math.Clamp(playerSpeed / expectedSpeed, 0, 1)
                    if playerSpeed < SMOOTH_CONFIG.minVelocityThreshold then speedRatio = 0 end
                    
                    -- ==========================================================
                    -- 🎯 ALIGNEMENT DU CORPS SUR LA BALLE (SANS BOUGER LA BALLE)
                    -- ==========================================================
                    if isChargingShot then
                        -- On calcule la direction vers la balle
                        local dirToBall = (ball:GetPos() - playerPos)
                        dirToBall.z = 0
                        local targetAngle = dirToBall:Angle()
                        
                        -- On force le personnage à regarder la balle
                        -- Cela synchronise son 'Forward' avec la position actuelle de la balle
                        ply:SetAngles(Angle(0, targetAngle.y, 0))
                    end

                    local targetPos
                    -- Ta structure de calcul (On n'y touche pas, la balle garde son décalage)
                    if not isMoving then
                        targetPos = playerPos + forward * config.forward
                    elseif isMovingForward and not isMovingLeft and not isMovingRight then
                        local adjDist = config.forward_front * (speedRatio * SMOOTH_CONFIG.velocityInfluence + (1 - SMOOTH_CONFIG.velocityInfluence))
                        targetPos = playerPos + forward * adjDist
                    elseif isMovingBack and not isMovingLeft and not isMovingRight then
                        local adjDist = config.forward_back * (speedRatio * SMOOTH_CONFIG.velocityInfluence + (1 - SMOOTH_CONFIG.velocityInfluence))
                        targetPos = playerPos + forward * adjDist
                    elseif isMovingRight and not isMovingForward and not isMovingBack then
                        local adjLat = config.lateral_side * (speedRatio * SMOOTH_CONFIG.velocityInfluence + (1 - SMOOTH_CONFIG.velocityInfluence))
                        targetPos = playerPos + forward * config.forward_side + right * adjLat
                    elseif isMovingLeft and not isMovingForward and not isMovingBack then
                        local adjLat = config.lateral_side * (speedRatio * SMOOTH_CONFIG.velocityInfluence + (1 - SMOOTH_CONFIG.velocityInfluence))
                        targetPos = playerPos + forward * config.forward_side - right * adjLat
                    elseif isMovingForward and isMovingRight then
                        local adjFwd = config.forward_front * 0.7 * (speedRatio * SMOOTH_CONFIG.velocityInfluence + (1 - SMOOTH_CONFIG.velocityInfluence))
                        local adjLat = config.lateral_side * 0.7 * (speedRatio * SMOOTH_CONFIG.velocityInfluence + (1 - SMOOTH_CONFIG.velocityInfluence))
                        targetPos = playerPos + forward * adjFwd + right * adjLat
                    elseif isMovingForward and isMovingLeft then
                        local adjFwd = config.forward_front * 0.7 * (speedRatio * SMOOTH_CONFIG.velocityInfluence + (1 - SMOOTH_CONFIG.velocityInfluence))
                        local adjLat = config.lateral_side * 0.7 * (speedRatio * SMOOTH_CONFIG.velocityInfluence + (1 - SMOOTH_CONFIG.velocityInfluence))
                        targetPos = playerPos + forward * adjFwd - right * adjLat
                    elseif isMovingBack and isMovingRight then
                        local adjFwd = config.forward_back * 0.8 * (speedRatio * SMOOTH_CONFIG.velocityInfluence + (1 - SMOOTH_CONFIG.velocityInfluence))
                        local adjLat = config.lateral_side * 0.5 * (speedRatio * SMOOTH_CONFIG.velocityInfluence + (1 - SMOOTH_CONFIG.velocityInfluence))
                        targetPos = playerPos + forward * adjFwd + right * adjLat
                    elseif isMovingBack and isMovingLeft then
                        local adjFwd = config.forward_back * 0.8 * (speedRatio * SMOOTH_CONFIG.velocityInfluence + (1 - SMOOTH_CONFIG.velocityInfluence))
                        local adjLat = config.lateral_side * 0.5 * (speedRatio * SMOOTH_CONFIG.velocityInfluence + (1 - SMOOTH_CONFIG.velocityInfluence))
                        targetPos = playerPos + forward * adjFwd - right * adjLat
                    else
                        targetPos = playerPos + forward * config.forward_front
                    end
                    
                    -- Tes calculs de physique (Intacts)
                    local groundTrace = util.TraceLine({
                        start = targetPos + Vector(0, 0, 100),
                        endpos = targetPos - Vector(0, 0, 200),
                        filter = {ply, ball}
                    })
                    local bRad = 14 * (BALL_SCALE or 0.7)
                    targetPos.z = groundTrace.Hit and (groundTrace.HitPos.z + bRad) or (playerPos.z + bRad)
                    
                    ball.SmoothedTarget = ball.SmoothedTarget or targetPos
                    ball.SmoothedTarget = LerpVector(FrameTime() * SMOOTH_CONFIG.lerpSpeed, ball.SmoothedTarget, targetPos)
                    
                    local currentVel = phys:GetVelocity()
                    local posError = ball.SmoothedTarget - ball:GetPos()
                    local springStrength = isSprinting and 50 or 45
                    local desiredVel = posError * springStrength
                    
                    phys:SetVelocity(Vector(Lerp(0.75, currentVel.x, desiredVel.x), Lerp(0.75, currentVel.y, desiredVel.y), currentVel.z))
                end
            end
        else
            if IsValid(ply.DribblingBall) then
                ply.DribblingBall.IsDribbled = false
                ply.DribblingBall.SmoothedTarget = nil
                ply.DribblingBall = nil
            end
        end
    end
end)

-- ============================
-- DÉSACTIVER LE SAUT
-- ============================

hook.Add("SetupMove", "FootballDisableJump", function(ply, mv, cmd)
    if ply:GetMoveType() == MOVETYPE_NOCLIP then return end
    if playerWeapons[ply] == 3 then
        local buttons = mv:GetButtons()
        if bit.band(buttons, IN_JUMP) > 0 then
            mv:SetButtons(bit.band(buttons, bit.bnot(IN_JUMP)))
        end
    end
end)
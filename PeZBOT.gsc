// PeZBOT 013p - IA mejorada + optimizacion de CPU (sobre 012p / Revival; autores: s/Hylton, PEZZALUCIFER, Lord_Gannondorf)
// IA (PezAI_*): amenaza/visibilidad, reaccion humana, giro anticipado, dispersion dinamica, memoria corta al ultimo punto visto, avisos al equipo, retirada a curarse, reparto en dominacion y reset al reaparecer.
// CPU: cache de dvars/jugadores/vision, rejilla espacial, A* sin structs con reutilizacion en pasillos, menos llamadas nativas y trabajo escalonado. Snipers e IsBeingObvious intactos; helicoptero desactivado.
// Dvars 013p: svr_pezbots_smart (x), svr_pezbots_awareness (x u), svr_pezbots_retreat (x), svr_pezbots_spawnprotect (x s), svr_pezbots_spawnprotect_bots (x), svr_pezbots_skill (x).

init()
{
	if (getdvar("svr_pezbots") == "")			        setdvar("svr_pezbots", 0);
	if (getdvar("svr_pezbots_axis") == "")			    setdvar("svr_pezbots_axis", 0);
	if (getdvar("svr_pezbots_allies") == "")			setdvar("svr_pezbots_allies", 0);
	if (getdvar("svr_pezbots_dewards") == "")			setdvar("svr_pezbots_dewards", 0);
	if (getdvar("svr_pezbots_drawdebug") == "")		setdvar("svr_pezbots_drawdebug", 0);
	if (getdvar("svr_pezbots_skill") == "")			setdvar("svr_pezbots_skill", 1.0);
	if (getdvar("svr_pezbots_botdmg_scale") == "")	setdvar("svr_pezbots_botdmg_scale", 0.85);
	if (getdvar("svr_pezbots_mode") == "")				setdvar("svr_pezbots_mode", "normal");
	if (getdvar("svr_pezbots_WPDrawRange") == "")		setdvar("svr_pezbots_WPDrawRange", 1000);
	if (getdvar("svr_pezbots_XPCheat") == "")			setdvar("svr_pezbots_XPCheat", 0);
	if (getdvar("svr_pezbots_grenadepickup") == "")    setdvar("svr_pezbots_grenadepickup", 1);
	if (getdvar("svr_pezbots_roundCount") == "")      	setdvar("svr_pezbots_roundCount", 2);
	if (getdvar("svr_pezbots_playstyle") == "")       	setdvar("svr_pezbots_playstyle", 2);
	if (getdvar("svr_pezbots_useperks") == "")       	setdvar("svr_pezbots_useperks", 1);
	if (getdvar("svr_pezbots_modelchoice") == "")      setdvar("svr_pezbots_modelchoice", 0);
	if (getdvar("g_force_autoassign") == "")           setdvar("g_force_autoassign", 0);
	if (getdvar("svr_pezbots_smart") == "")            setdvar("svr_pezbots_smart", 1);
	if (getdvar("svr_pezbots_awareness") == "")        setdvar("svr_pezbots_awareness", 2000);
	if (getdvar("svr_pezbots_retreat") == "")          setdvar("svr_pezbots_retreat", 1);
	if (getdvar("svr_pezbots_spawnprotect") == "")      setdvar("svr_pezbots_spawnprotect", 5);
	if (getdvar("svr_pezbots_spawnprotect_bots") == "") setdvar("svr_pezbots_spawnprotect_bots", 0);

	
	level.maxroundCount = getdvarint("svr_pezbots_roundCount", 2, 0, 32, "int");
	level.roundCount = getdvarint("tdm_roundCount", 0, 0, 32, "int");
	level.botbattlechatter = getdvarint("svr_pezbots_chatter", 1, 0, 1, "int");

	// 013p: cache de configuracion, jugadores y estado de IA
	level.pezIsDM = (getdvar("g_gametype") == "dm");
	level.pezDevMode = (getdvar("svr_pezbots_mode") == "dev");
	level.pezSightPos = [];
	level.pezSightTime = [];
	level.pezSightEnt = [];
	level.pezAlive = [];
	PezAI_RefreshConfig();
	thread PezAI_ConfigWatcher();
	thread PezAI_PlayerCache();

	if (getdvar("svr_pezbots_playstyle") == "1")
	{
	    level.botCrouchObj = 500;
		level.botwalkspeed = 8.5;
		level.botRunDist = 350;
	}
	else
	{
	    level.botCrouchObj = 1200;
		level.botwalkspeed = 8.0;
		level.botRunDist = 550;
	}
	
	setdvar("svr_pezbots_classPicker", 0);
	
	setdvar("sv_punkbuster", 0);
    setdvar("scr_hardpoint_allowhelicopter", 0);
	setdvar("tdm_roundCount", 0);
	
    level.smokeList = [];
    level.smokeListCount = 0;

    // Revival 0.0.27-test: lightweight team-shared danger memory.
    level.revivalDeathHeatAllies = [];
    level.revivalDeathHeatAxis = [];
    level.revivalDeathHeatTimeAllies = [];
    level.revivalDeathHeatTimeAxis = [];
    level.bDefusingBomb = false;
	level.botTalking = false;
	level.bot_battlechatter = 1;
	level.minDistToObj = undefined;

    // Revival 0.0.12: shared waypoint-traffic cache.
    level.revivalWaypointTraffic = [];
    thread UpdateWaypointTrafficCache();

    //load waypoints for level
	thread Waypoints\select_map::choose();

    if(getdvar("svr_pezbots_mode") == "dev")
    { 
        setdvar("svr_pezbots_drawdebug", 1);
        PezAI_RefreshConfig();
  	    thread waitPlayer();
        thread DrawStaticWaypoints();
    }
    else
    {
  	    thread StartNormal();
  	    thread XPCheat();
  	    thread MonitorPlayerMovement();
  	    thread UpdateSmokeList();
        thread DrawStaticWaypoints();
    }	

    //gemini sugerencia
    thread HookSniperDamage();
    thread MonitorHumanSnipers();
    thread DisableHelicopterHardpoint();
    thread InitHumanExtraRpgAmmo();
    // fin gemini sugerencia

    // proteccion de aparicion para humanos y bots (ver PezAI_SpawnProtInit)
    level.pezSpawnProtLabel = &"concentrate noob: ";
    precacheString(level.pezSpawnProtLabel);
    thread PezAI_SpawnProtInit();

}

waitPlayer()
{
	while(1)
	{
		level waittill("connected", player);
		if (!isDefined(level.plr) || !isPlayer(level.plr))
		{
			level.plr = player;
			if(getDvar("svr_pezbots_mode") == "dev")
			{
			    level.plr thread InitWaypoints();
				level StartDev();
				player waittill("disconnect");
				wait 0.5;
				level.plr = undefined;
				break;
			}
		}
	}
}

InitWaypoints()
{
	self endon("disconnect");
	
	spawnpointname = "mp_tdm_spawn";
	level.spawnpoints = getentarray(spawnpointname, "classname");
  
	for(i = 0; i < level.waypoints.size; i++)
		level.waypoints[i].selected = false;
  
	if(level.waypoints.size == 0)
	{
		for(i = 0; i < level.spawnpoints.size; i++)
		{
			angle = anglesToForward(level.spawnpoints[i].angles);
			angle = common_scripts\utility::vectorScale(angle, 30);
			origin = level.spawnpoints[i].origin + angle;
      
			level.plr setOrigin(origin);
			AddWaypoint(origin);
		}
	} 
}

// monitors player movement for "Obvious" sentient behaviours
// also checks for buggy bots and kills them
MonitorPlayerMovement()
{
    while(1)
    {
        matchPaused = ((isDefined(level.inPrematchPeriod) && level.inPrematchPeriod) || (isDefined(level.gameEnded) && level.gameEnded));

        if(isDefined(level.players))
        {
            for(i = 0; i < level.players.size; i++)
            {
                player = level.players[i];
                if(!isDefined(player) || !isDefined(player.sessionstate))
                    continue;

                if(player.sessionstate == "playing")
                {
                    if(!isdefined(player.lastOrigin))
                    {
                        player.lastOrigin = player.origin;
                        player.fVelSquared = 0;
                        player.pezDisp = (0,0,0);
                    }
                    else
                    {
                        player.fVelSquared = DistanceSquared(player.origin, player.lastOrigin);

                        // 013p: desplazamiento de los ultimos 0.1s (lo usa el bot para anticipar el movimiento al apuntar)
                        player.pezDisp = player.origin - player.lastOrigin;
                    }

                    player.lastOrigin = player.origin;

                    if(isDefined(player.bIsBot) && player.bIsBot)
                    {
                        if(matchPaused || player IsStunned())
                        {
                            player.buggyBotCounter = 0;
                        }
                        else if(player.fVelSquared <= 4)
                        {
                            player.buggyBotCounter++;
                        }
                        else
                        {
                            player.buggyBotCounter = 0;
                        }

                        if(isdefined(level.killpoints) && isdefined(level.killpointCount))
                        {
                            for(k = 0; k < level.killpointCount; k++)
                            {
                                if(DistanceSquared(player.origin, level.killpoints[k].origin) <= 200)
                                {
                                    player BotSuicide(k);
                                    break;
                                }
                            }
                        }

                        //stuck so reset
                        if(!matchPaused && player.buggyBotCounter >= 20)
                        {
                            player BotReset();
                        }
                    }
                }
                else
                {
                    player.lastOrigin = undefined;
                    player.fVelSquared = 0;
                    player.pezDisp = (0,0,0);
                    if(isDefined(player.bIsBot) && player.bIsBot)
                        player.buggyBotCounter = 0;
                }
            }
        }
        wait 0.1;
    }
}

// can we debugdraw???
CanDebugDraw()
{
    // 013p: valor en cache (PezAI_ConfigWatcher lo refresca una vez por segundo).
    // Antes se leia el dvar con getdvarInt en cada frame, para cada bot y cada traza.
    if(isDefined(level.pezDebugDraw))
        return level.pezDebugDraw;

    if(getdvarInt("svr_pezbots_drawdebug") >= 1)
        return true;
    else
        return false;
}

PreCache()
{
    precacheItem("ak47_mp_pezbot_stand_walk");
    precacheItem("ak47_mp_pezbot_stand_run");
    precacheItem("ak47_mp_pezbot_crouch_walk");
    precacheItem("ak47_mp_pezbot_climb_up");
	precacheItem("frag_mp_pezbot_stand_grenade");
	precacheItem("smoke_mp_pezbot_stand_grenade");
	precacheItem("concussion_mp_pezbot_stand_grenade");
	precacheItem("flash_mp_pezbot_stand_grenade");
	precacheItem("rpg_mp_pezbot_stand_grenade");
	precacheItem("knife_pezbot_mp");
	
	precachestring(&"DEBUG_AUTO_ON");
	precachestring(&"DEBUG_PEZ_LOADED");
	precachestring(&"DEBUG_PEZ_NOSUPPORT");
	precachestring(&"DEBUG_CHANGE_NORMAL");
	precachestring(&"DEBUG_CHANGE_CLIMB");
	precachestring(&"DEBUG_CHANGE_KILLZONE");
	
	precacheMenu("restart_server");
}

endMap()
{
	map = getDvar("mapname");
	type = getDvar("g_gametype");
 
	loadMap(map, type);
}

loadMap(map, type)
{
    players = level.players;
	for ( index = 0; index < players.size; index++ )
	{
		setDvar("tdm_roundCount", (level.roundCount+1));
		
		player = players[index];
		if(getDvarInt("tdm_roundCount") >= level.maxroundCount)
		{ 
	        
		    if(isdefined(player))
			{
				player closeMenu();
				player closeInGameMenu();
				wait 0.1;
				player openMenu("restart_server");
			}
        }
		else
		{
		    if(isdefined(player))
			{
		        player closeMenu();
                player closeInGameMenu();
			}
			
        }
	}
	
	if(getDvarInt("tdm_roundCount") < level.maxroundCount)
	    exitLevel(false);    
}

AddTargetable(name)
{
    i = self.targetables.size;
    self.targetables[i] = spawn("script_origin", (0,0,0));
    wait 0.05;
    self.targetables[i] linkto(self, name, (0,0,0), (0,0,0));
}

// initialises target positions on bot
InitTargetables()
{
    if(isdefined(self.bIsBot))
    {
        //clamp to ground on spawn   
        trace = bulletTrace(self.origin + (0,0,50), self.origin + (0,0,-200), false, self);
        if(trace["fraction"] < 1 && !isdefined(trace["entity"]))
        {
            self SetOrigin(trace["position"]);
        }
    
   	    self PickRandomActualWeapon();
        self attach(getWeaponModel(self.actualWeapon), "TAG_WEAPON_RIGHT", true);
    }

    self.targetables = [];
    AddTargetable("j_spine4");
	
	if (getdvar("svr_pezbots_mode") != "normal") self thread Developer();
}

Developer()
{
   wait 10;
   setdvar("developer_script", 0);
}

// Destroys target positions on bot
DeinitTargetables()
{
	if(isdefined(self.targetables))
	{
		for(i = 0; i < self.targetables.size; i++) 
		{
			self.targetables[i] unlink();
			self.targetables[i] delete();
		}
		self.targetables = undefined;
	}	
}

// gets a target position
GetTargetablePos()
{
    //if(isdefined(self.targetables))
    //{
    //    return self.targetables[randomint(self.targetables.size)] GetOrigin();
    //}

    if(isDefined(self.bIsBot) && self.bIsBot && isDefined(self.stance) && self.stance == "crouch")
        return self.origin + (0, 0, 25);

    eye = self GetEye();
    return (eye[0], eye[1], self.origin[2] + ((eye[2] - self.origin[2]) * 0.55));
}

// resets a bot
BotSuicide(location)
{
    self notify("BotSuicide");
  
    self StopShooting();
    self BotGoal_ClearGoals();
   
    self.state = "combat";
	self.stance = "stand";
  
    self.isBombCarrier = false;
    self.bombActionTimer = 0;
	self.vMoveDirection = (0,1,0);
	self.fMoveSpeed = 0.0;
	self.bFaceNearestEnemy = true;
	self.buggyBotCounter = 0;
	self.lastOrigin = self.origin;
	self.bIsBot = true;
	self.bSpamAnims = false;

	self.vObjectivePos = self.origin;
    self.bClampToGround = true;
  
	self.commandIssued = "-1";
	self.bFollowTheLeader = false;
 	self.bSuppressingFire = false;
	self.leader = undefined;
	self.currentStaticWp = -1;
	self.vDodgeObjective = undefined;
	self.flankSide = (randomIntRange(0,2) - 0.5) * 2.0;
	self.fTargetMemory = gettime()-15000;
	self.rememberedTarget = undefined;
	self.iShouldCrouch = randomIntRange(0,2);
  
    iprintln("Map violation: " + self.name + ", Killpoint " + location);
	println("Map violation: " + self.name + ", Killpoint " + location);
	self Suicide();
}

BotReset()
{
    self notify("BotReset");
    self notify("BotMovementComplete");
    self notify("BotClimbComplete");

    if(isDefined(self.attachmentMover))
    {
        self unlink();
        self.attachmentMover delete();
        self.attachmentMover = undefined;
    }

    self StopShooting();
    self BotGoal_ClearGoals();

    self.state = "combat";
    self.stance = "stand";

    self.isBombCarrier = false;
    self.bombActionTimer = 0;
    self.bPlantingBomb = false;
    self.bMeleeAttacking = false;
    self.vMoveDirection = (0,1,0);
    self.vMoveTarget = undefined;
    self.fMoveSpeed = 0.0;
    self.fBaseMoveSpeed = 0.0;
    self.bFaceNearestEnemy = true;
    self.buggyBotCounter = 0;
    self.lastOrigin = self.origin;
    self.bIsBot = true;
    self.bSpamAnims = false;

    self.vObjectivePos = self.origin;
    self.bClampToGround = true;

    self.commandIssued = "-1";
    self.bFollowTheLeader = false;
    self.bSuppressingFire = false;
    self.bHoldPosition = false;
    self.leader = undefined;
    self.currentStaticWp = -1;
    self.previousStaticWp = -1;
    self.vDodgeObjective = undefined;
    self.vRevivalMoveDirection = undefined;
    self.vRevivalMoveTarget = undefined;
    self.revivalPushTargetWp = -1;
    self.revivalPushTargetUntil = 0;
    self.revivalNearestWpCacheTime = undefined;
    self.revivalCloserCacheTime = undefined;
    self.pezCloserObjTime = undefined;
    self.pezObjTime = undefined;
    self.pezObjApplied = undefined;
    self.pezObjFor = undefined;
    self.concussionEndTime = 0;

    self.flankSide = (randomIntRange(0,2) - 0.5) * 2.0;
    self.fTargetMemory = gettime()-15000;
    self.rememberedTarget = undefined;
    self.iShouldCrouch = randomIntRange(0,2);

    self.pezVisTime = undefined;
    self.pezVisRes = undefined;
    self.pezSepTick = 0;
    self.pezSepDir = (0,0,0);
    self.pezSepCount = 0;

    self PezAI_ResetTransient();

    // Anti-stuck real: si resetea repetidamente en el mismo punto, reposiciona al waypoint cercano o reaparece
    nowReset = gettime();
    if(isDefined(self.pezResetAnchorOrigin) && isDefined(self.pezLastResetTime) && (nowReset - self.pezLastResetTime) < 12000 && DistanceSquared(self.origin, self.pezResetAnchorOrigin) < 2304)
    {
        if(!isDefined(self.pezConsecutiveResets))
            self.pezConsecutiveResets = 1;
        self.pezConsecutiveResets++;
    }
    else
    {
        self.pezResetAnchorOrigin = self.origin;
        self.pezConsecutiveResets = 1;
    }
    self.pezLastResetTime = nowReset;

    if(self.pezConsecutiveResets >= 2 && isDefined(level.waypoints) && level.waypointCount > 0)
    {
        unstuckWp = GetNearestStaticWaypoint(self.origin);
        if(isDefined(unstuckWp) && unstuckWp >= 0 && unstuckWp < level.waypointCount)
        {
            targetWp = unstuckWp;
            // A partir del 3er reset seguido, salta a un hijo enlazado para salir del nodo problemático
            if(self.pezConsecutiveResets >= 3 && isDefined(level.waypoints[unstuckWp].childCount) && level.waypoints[unstuckWp].childCount > 0)
            {
                pickChild = randomInt(level.waypoints[unstuckWp].childCount);
                childIdx = level.waypoints[unstuckWp].children[pickChild];
                if(isDefined(childIdx) && childIdx >= 0 && childIdx < level.waypointCount)
                    targetWp = childIdx;
            }

            unstuckPos = level.waypoints[targetWp].origin;
            if(self.pezConsecutiveResets < 4 && DistanceSquared(self.origin, unstuckPos) < (450 * 450))
            {
                self SetOrigin(unstuckPos);
                self.lastOrigin = self.origin;
                self.vObjectivePos = self.origin;
            }
            else if(self.pezConsecutiveResets >= 4)
            {
                self.pezConsecutiveResets = 0;
                self.pezResetAnchorOrigin = undefined;
                self Suicide();
                return;
            }
        }
    }

    self SetAnim(self.weaponPrefix, self.stance, "craim");
}

// called when bot connects, restarts threads if they were stopped by disconnect
Connected()
{
    println("connected called on bot");
  
    if(isdefined(self.pers["team"]) && issubstr(self.name, "bot"))
    {
        if(!isdefined(self.bThreadsRunning) || (isdefined(self.bThreadsRunning) && self.bThreadsRunning == false))
        {
            println("Restarting threads for " + self.name);
            self.selectedClass = true;
            self.weaponPrefix = "ak47_mp";
            self BotReset();
            self thread PeZBOTMainLoop();
        }
    }
}

// called when bot disconnects
Disconnected()
{

}

// kicks all bots
KickAllBots()
{
	if(getdvar("svr_pezbots_botKickCount") != "")
	{
	    if(getdvarint("svr_pezbots_botKickCount") > 0)
	    {
            return;	  
	    }
	}

    humanPlayerCount = 0;
    botKickCount = 0;
	players = level.players;
	if(players.size > 0)
	{
		for(i = 0; i < players.size; i++)
		{
			player = players[i];
			if(isDefined(player.bIsBot) && player.bIsBot)
			{
			    entityNumber = player getEntityNumber();
	            kick(entityNumber);
	            if(!isDefined(player.bIsDog))
	            {
	                botKickCount++;
	            }
			}
			else
			{
			    humanPlayerCount++;
			}
		}
	}	

	setDvar("svr_pezbots_botKickCount", botKickCount);
	setDvar("svr_pezbots_humanPlayerCount", humanPlayerCount);
    setDvar("svr_pezbots_botKickProcess", 1);
}

// kicks all bots
KickAllAxisBots()
{
	if(getdvar("svr_pezbots_botKickCount_axis") != "")
	{
	    if(getdvarint("svr_pezbots_botKickCount_axis") > 0)
	    {
            return;	  
	    }
	}

    humanAxisPlayerCount = 0;
    botKickCountaxis = 0;
	players = level.players;
	if(players.size > 0)
	{
		for(i = 0; i < players.size; i++)
		{
			player = players[i];
			if(isDefined(player.bIsBot) && player.bIsBot && player.pers["team"] == "axis")
			{
			    entityNumber = player getEntityNumber();
	            kick(entityNumber);
	            if(!isDefined(player.bIsDog))
	            {
	                botKickCountaxis++;
	            }
			}
			else
			{
			    humanAxisPlayerCount++;
			}
		}
	}	

	setDvar("svr_pezbots_botKickCount_axis", botKickCountaxis);
	setDvar("svr_pezbots_humanAxisPlayerCount", humanAxisPlayerCount);
    setDvar("svr_pezbots_botKickProcess", 1);
}

// kicks all bots
KickAllAlliesBots()
{
	if(getdvar("svr_pezbots_botKickCount_allies") != "")
	{
	    if(getdvarint("svr_pezbots_botKickCount_allies") > 0)
	    {
            return;	  
	    }
	}

    humanAlliesPlayerCount = 0;
    botKickCountallies = 0;
	players = level.players;
	if(players.size > 0)
	{
		for(i = 0; i < players.size; i++)
		{
			player = players[i];
			if(isDefined(player.bIsBot) && player.bIsBot && player.pers["team"] == "allies")
			{
			    entityNumber = player getEntityNumber();
	            kick(entityNumber);
	            if(!isDefined(player.bIsDog))
	            {
	                botKickCountallies++;
	            }
			}
			else
			{
			    humanAlliesPlayerCount++;
			}
		}
	}	

	setDvar("svr_pezbots_botKickCount_allies", botKickCountallies);
	setDvar("svr_pezbots_humanAlliesPlayerCount", humanAlliesPlayerCount);
    setDvar("svr_pezbots_botKickProcess", 1);
}

PrintPlayerPos()
{
    while(1)
    {
        if(isDefined(level.players))
        {
            for(i = 0; i < level.players.size; i++)
            {
                if(!isDefined(level.players[i].bIsBot))
                {
                    iprintln("pos: " + level.players[i].origin[0] + ", " + level.players[i].origin[1] + ", " + level.players[i].origin[2]);
                }
            }
        }
        wait 2.0;
    }
}

// returns one of the buttons pressed
GetButtonPressed()
{
    if(isDefined(self))
    {
        if(self attackbuttonpressed())
        {
            return "AddWaypoint";
        }
	    else
	    if(self secondaryoffhandbuttonpressed())
        {
            return "ChangeWaypointType";
        }
        else
        if(self adsbuttonpressed())
        {
            return "DeleteWaypoint";
        }
        else
        if(self usebuttonpressed())
        {
            return "LinkWaypoint";
        }
        else
        if(self fragbuttonpressed())
        {
            return "UnlinkWaypoint";
        }
        else
        if(self meleebuttonpressed())
        {
            return "SaveWaypoints";
        }
    }
  
    return "none";
}

// Start in dev mode
StartDev()
{
	wait 5;
    level.wpToLink = -1;
    level.wpToChange = -1;
    level.linkSpamTimer = gettime();
    level.saveSpamTimer = gettime();
    level.changeSpamTimer = gettime();
	curselwp = undefined;
    lastview = undefined; 
    startorigin = undefined;
    lastwp = undefined;
    autowp = false;
	savewp = false;
	level.viewofs[0] = (16,16,112);
    level.viewofs[1] = (-16,16,112);
    level.viewofs[2] = (16,-16,112);
    level.viewofs[3] = (-16,-16,112);
  
    level.viewofs[4] = (16,16,96);
    level.viewofs[5] = (-16,16,96);
    level.viewofs[6] = (16,-16,96);
    level.viewofs[7] = (-16,-16,96);
	
	level.viewofs[8] = (16,16,80);
    level.viewofs[9] = (-16,16,80);
    level.viewofs[10] = (16,-16,80);
    level.viewofs[11] = (-16,-16,80);
  
    level.viewofs[12] = (16,16,64);
    level.viewofs[13] = (-16,16,64);
    level.viewofs[14] = (16,-16,64);
    level.viewofs[15] = (-16,-16,64);
	
	level.viewofs[16] = (16,16,48);
    level.viewofs[17] = (-16,16,48);
    level.viewofs[18] = (16,-16,48);
    level.viewofs[19] = (-16,-16,48);
  
    level.viewofs[20] = (16,16,32);
    level.viewofs[21] = (-16,16,32);
    level.viewofs[22] = (16,-16,32);
    level.viewofs[23] = (-16,-16,32);
  
    level.viewofs[24] = (16,16,16);
    level.viewofs[25] = (-16,16,16);
    level.viewofs[26] = (16,-16,16);
    level.viewofs[27] = (-16,-16,16);
	setDvar("bot_autowp", "0");
	setDvar("bot_savewp", "0");
	setDvar("bot_deletewp", "0");
	setDvar("bot_addkp", "0");
	setDvar("sp_gotonextsp", "0");
  
    while(1)
    {
        level.players = getentarray("player", "classname");
	    level.playerPos = level.players[0].origin;

	    // Meatbot based auto waypoint function
		dvar = getDvarInt("bot_autowp");
	    if (!autowp && dvar>60)
	    {
		    level.wpToLink = -1;
		    autowp = true;
			thread AutoNotify();
		    if (isdefined(level.curselwp))
		    {

				level.waypoints[level.curselwp].selected = false;
			    level.waypoints[level.curselwp] notify("unselect");
			    wait .1;
		    }

			AddautoWaypoint(level.playerPos);
		    lastwp = level.waypoints.size-1;
		    level.waypoints[lastwp].selected = true;
            level.curselwp = lastwp;
		    lastview = level.waypoints[lastwp].origin;
		    startorigin = lastview;
	    }
	    else
	    if (autowp && (distance(level.playerPos, lastview) > 60 || dvar<60))
	    {
		    
			if (dvar<60) 
		    {
			    autowp = false;
			    startmark = undefined;
				if(isdefined(level.plr.autonotify))
	                level.plr.autonotify destroy();
		    }

		    dist = distance(level.playerPos, startorigin);
		    view = false;
		    for (i=0; i<level.viewofs.size; i++)
		    {
			    view = bullettracepassed(level.playerPos+level.viewofs[i], startorigin+level.viewofs[i], false, self);
			    if (!view)
				    break;
		    }
		
		    if(!view || dist > dvar || (!autowp && dist > 60)) 
		    {
				AddAutoWaypoint(level.playerPos);
			    lastwp = level.curselwp;
			    startorigin = lastview;	
		    }
			
		    lastview = level.playerPos;
	    }
		
		dvar = getDvar("bot_savewp");
        if(dvar != "")
        {
	        SaveStaticWaypoints();
            wait .5;
            setDvar("bot_savewp", "");
        }
		
		dvar = getDvar("bot_deletewp");
        if(dvar != "0")
        {
			if(isdefined(level.players))
			{
				DeleteWaypoint(level.playerPos);
			    wait .5;
                setDvar("bot_deletewp", "0");
			}
        }
		
		dvar = getDvar("bot_addkp");
        if(dvar != "0")
        {
			if(isdefined(level.players))
			{
				AddKillpoint(level.playerPos);
			    wait .5;
                setDvar("bot_addkp", "0");
			}
        }
		
		dvar = getDvar("sp_gotonextsp");
	    if (dvar != "0") 
	    { 
            
			if(isdefined(level.players))
			{
				CurrentSpawnpoint = -1;
				CurrentSpawnpoint = GetNearestSpawnpoint(level.playerPos);
				
				size = level.spawnpoints.size;

				if(CurrentSpawnpoint >= size-1)
				    CurrentSpawnpoint = (size-1) - CurrentSpawnpoint;
				else
                    CurrentSpawnpoint = CurrentSpawnpoint+1;
            
				level.players[0] setplayerangles(level.spawnpoints[CurrentSpawnpoint].angles);
                level.players[0] setOrigin(level.spawnpoints[CurrentSpawnpoint].origin);
				iprintln("Current Spawnpoint is " + CurrentSpawnpoint);
				
				setDvar("sp_gotonextsp", "0");
			}
		}		
			
		level.playerPos = level.players[0].origin;
        switch(level.players[0] GetButtonPressed())
        {
            case "AddWaypoint":
            {
                AddWaypoint(level.playerPos);
                break;
            }
	  
	        case "ChangeWaypointType":
            {
                ChangeWaypointType(level.playerPos);
		        level.wpTochange = -1;
                break;
            }
      
            case "DeleteWaypoint":
            {
                DeleteWaypoint(level.playerPos);
                level.wpToLink = -1;
                break;
            }
      
            case "LinkWaypoint":
            {
                LinkWaypoint(level.playerPos);
                break;
            }
      
            case "UnlinkWaypoint":
            {
                UnLinkWaypoint(level.playerPos);
                break;
            }
      
            case "SaveWaypoints":
            {
                SaveStaticWaypoints();
                break;
            }
    
            default:
            break;
        }
        wait 0.001;  
    }
}

// Add Hud Text
AutoNotify()
{
    level.plr.autonotify = newClientHudElem(level.plr);
	level.plr.autonotify.horzAlign = "fullscreen";
	level.plr.autonotify.vertAlign = "fullscreen";
	level.plr.autonotify.alignX = "left";
	level.plr.autonotify.alignY = "middle";
	level.plr.autonotify.color = (1,1,1);
	level.plr.autonotify.x = 220;
	level.plr.autonotify.y = 50;
	level.plr.autonotify.archived = false;
	level.plr.autonotify.font = "default";
	level.plr.autonotify.fontscale = 2;
	level.plr.autonotify setText(&"DEBUG_AUTO_ON");
}

// returns an index to the nearest spawnpoint
GetNearestSpawnpoint(pos)
{
    if(!isDefined(level.spawnpoints))
    {
        return -1;
    }

    Spawnpoint = -1;
    nearestDistance = 9999999999;
    for(i = 0; i < level.spawnpoints.size; i++)
    {
        distance = Distance(pos, level.spawnpoints[i].origin);
    
        if(distance < nearestDistance)
        {
            nearestDistance = distance;
            Spawnpoint = i;
        }
    }
  
    return Spawnpoint;
}

// Changes waypoint type
ChangeWaypointType(pos)
{
    if((gettime()-level.changeSpamTimer) < 1000)
    {
        return;
    }
    level.changeSpamTimer = gettime();
  
    wpTochange = -1;
  
    for(i = 0; i < level.waypointCount; i++)
    {
        distance = distance(level.waypoints[i].origin, pos);
    
        if(distance <= 30.0)
        {
            wpTochange = i;
            break;
        }
    }
  
	if(wpTochange != -1)
    {
        if(level.waypoints[wpTochange].type == "stand")
        { 
            level.waypoints[wpTochange].type = "climb";
            iprintln(&"DEBUG_CHANGE_CLIMB");
			angle = level.plr getplayerangles();
			level.waypoints[wpTochange].angles = angle;
			return;
        }
		
		if(level.waypoints[wpTochange].type == "climb")
        { 
            level.waypoints[wpTochange].type = "stand";
            iprintln(&"DEBUG_CHANGE_NORMAL");
			angle = level.plr getplayerangles();
			level.waypoints[wpTochange].angles = -1;
			return;
        }
    }
}
   
// Adds a waypoint to the static waypoint list
AddWaypoint(pos)
{
    for(i = 0; i < level.waypointCount; i++)
    {
        distance = distance(level.waypoints[i].origin, pos);
    
        if(distance <= 30.0)
        {
            return;
        }
    }

    level.waypoints[level.waypointCount] = spawnstruct();
    level.waypoints[level.waypointCount].origin = pos;
    level.waypoints[level.waypointCount].type = "stand";
    level.waypoints[level.waypointCount].children = [];
    level.waypoints[level.waypointCount].childCount = 0;
    level.waypointCount++;

    iprintln("Waypoint Added"); 
}

// Adds a waypoint to the static waypoint list
AddAutoWaypoint(pos)
{
    for(i = 0; i < level.spawnpoints.size; i++)
    {
        distance = distance(level.spawnpoints[i].origin, pos);
    
        if(distance <= 30.0)
        {
            LinkWaypoint(level.playerPos);
	        return;
        }
    }
	
	for(i = 0; i < level.waypointCount; i++)
    {
        distance = distance(level.waypoints[i].origin, pos);
    
        if(distance <= 30.0)
        {
            LinkWaypoint(level.playerPos);
	        return;
        }
    }

    level.waypoints[level.waypointCount] = spawnstruct();
    level.waypoints[level.waypointCount].origin = pos;
    level.waypoints[level.waypointCount].type = "stand";
    level.waypoints[level.waypointCount].children = [];
    level.waypoints[level.waypointCount].childCount = 0;
    level.waypointCount++;

    iprintln(&"DEBUG_WAYPOINT_ADD");
    LinkAutoWaypoint(level.playerPos);
    wait .5;
    LinkAutoWaypoint(level.playerPos);
}

// Adds a kill point to the killpoint list
AddKillpoint(pos)
{
    if(!isdefined(level.killpointCount)) level.killpointCount = 0;
	else
	{
		for(i = 0; i < level.killpointCount; i++)
		{
			distance = distance(level.killpoints[i].origin, pos);
		
			if(distance <= 50.0)
			{
				return;
			}
		}
	}

    level.killpoints[level.killpointCount] = spawnstruct();
    level.killpoints[level.killpointCount].origin = pos;
    level.killpoints[level.killpointCount].type = "Killzone";
    level.killpoints[level.killpointCount].children = [];
    level.killpoints[level.killpointCount].childCount = 0;
    level.killpointCount++;

    iprintln(&"DEBUG_KILLPOINT_ADD");
}

// Adds a climbing waypoint to the static waypoint list
AddClimbWaypoint(pos)
{
    for(i = 0; i < level.waypointCount; i++)
    {
        distance = distance(level.waypoints[i].origin, pos);
    
        if(distance <= 30.0)
        {
            return;
        }
    }

    level.waypoints[level.waypointCount] = spawnstruct();
    level.waypoints[level.waypointCount].origin = pos;
    level.waypoints[level.waypointCount].type = "climb";
    level.waypoints[level.waypointCount].children = [];
    level.waypoints[level.waypointCount].childCount = 0;
    level.waypointCount++;

    iprintln("Climb Waypoint Added");
}

// removes a waypoint from the static waypoint list
DeleteWaypoint(pos)
{
    for(i = 0; i < level.waypointCount; i++)
    {
        distance = distance(level.waypoints[i].origin, pos);
    
        if(distance <= 30.0)
        {
            //remove all links in children
            //for each child c
            for(c = 0; c < level.waypoints[i].childCount; c++)
            {
                //remove links to its parent i
                for(c2 = 0; c2 < level.waypoints[level.waypoints[i].children[c]].childCount; c2++)
                {
                    // child of i has a link to i as one of its children, so remove it
                    if(level.waypoints[level.waypoints[i].children[c]].children[c2] == i)
                    {
                        //remove entry by shuffling list over top of entry
                        for(c3 = c2; c3 < level.waypoints[level.waypoints[i].children[c]].childCount-1; c3++)
                        {
                            level.waypoints[level.waypoints[i].children[c]].children[c3] = level.waypoints[level.waypoints[i].children[c]].children[c3+1];
                        }
                        //removed child
                        level.waypoints[level.waypoints[i].children[c]].childCount--;
                        break;
                    }
                }
            }
      
            //remove waypoint from list
            for(x = i; x < level.waypointCount-1; x++)
            {
                level.waypoints[x] = level.waypoints[x+1];
            }
            level.waypointCount--;
      
            //reassign all child links to their correct values
            for(r = 0; r < level.waypointCount; r++)
            {
                for(c = 0; c < level.waypoints[r].childCount; c++)
                {
                    if(level.waypoints[r].children[c] > i)
                    {
                        level.waypoints[r].children[c]--;
                    }
                }
            }
            iprintln("Waypoint Deleted");
      
            return;
        }
    }
  
    if(isdefined(level.killpoints))
	{
		for(i = 0; i < level.killpointCount; i++)
		{
			distance = distance(level.killpoints[i].origin, pos);
		
			if(distance <= 50.0)
			{
				for(c = 0; c < level.killpoints[i].childCount; c++)
				{
					for(c2 = 0; c2 < level.killpoints[level.killpoints[i].children[c]].childCount; c2++)
					{
						if(level.killpoints[level.killpoints[i].children[c]].children[c2] == i)
						{
							for(c3 = c2; c3 < level.killpoints[level.killpoints[i].children[c]].childCount-1; c3++)
							{
								level.killpoints[level.killpoints[i].children[c]].children[c3] = level.killpoints[level.killpoints[i].children[c]].children[c3+1];
							}
							level.killpoints[level.killpoints[i].children[c]].childCount--;
							break;
						}
					}
				}
		  
				for(x = i; x < level.killpointCount-1; x++)
				{
					level.killpoints[x] = level.killpoints[x+1];
				}
				level.killpointCount--;
		  
				for(r = 0; r < level.killpointCount; r++)
				{
					for(c = 0; c < level.killpoints[r].childCount; c++)
					{
						if(level.killpoints[r].children[c] > i)
						{
							level.killpoints[r].children[c]--;
						}
					}
				}
				iprintln(&"DEBUG_KILLPOINT_DELETE");
				return;
			}
		}
	}
}

//Links one waypoint to another
LinkWaypoint(pos)
{
    //dont spam linkage
    if((gettime()-level.linkSpamTimer) < 1000)
    {
        return;
    }
    level.linkSpamTimer = gettime();
  
    wpToLink = -1;
  
    for(i = 0; i < level.waypointCount; i++)
    {
        distance = distance(level.waypoints[i].origin, pos);
    
        if(distance <= 30.0)
        {
            wpToLink = i;
            break;
        }
    }
  
    //if the nearest waypoint is valid
    if(wpToLink != -1)
    {
        //if we have already pressed link on another waypoint, then link them up
        if(level.wpToLink != -1 && level.wpToLink != wpToLink)
        {
            level.waypoints[level.wpToLink].children[level.waypoints[level.wpToLink].childcount] = wpToLink;
            level.waypoints[level.wpToLink].childcount++;
      
            level.waypoints[wpToLink].children[level.waypoints[wpToLink].childcount] = level.wpToLink;
            level.waypoints[wpToLink].childcount++;
      
            iprintln("Waypoint " + wpToLink + " Linked to " + level.wpToLink);
            level.wpToLink = -1;
        }
        else //otherwise store the first link point
        {
            level.wpToLink = wpToLink;
            iprintln("Waypoint Link Started");
        }
    }
    else
    {
        level.wpToLink = -1;
        iprintln("Waypoint Link Cancelled");
    }
}

//Links one waypoint to another
LinkAutoWaypoint(pos)
{
    //dont spam linkage
    if((gettime()-level.linkSpamTimer) < 50)
    {
        return;
    }
    level.linkSpamTimer = gettime();
  
    wpToLink = -1;
  
    for(i = 0; i < level.waypointCount; i++)
    {
        distance = distance(level.waypoints[i].origin, pos);
    
        if(distance <= 30.0)
        {
            wpToLink = i;
            break;
        }
    }
  
    //if the nearest waypoint is valid
    if(wpToLink != -1)
    {
        //if we have already pressed link on another waypoint, then link them up
        if(level.wpToLink != -1 && level.wpToLink != wpToLink)
        {
            level.waypoints[level.wpToLink].children[level.waypoints[level.wpToLink].childcount] = wpToLink;
            level.waypoints[level.wpToLink].childcount++;
      
            level.waypoints[wpToLink].children[level.waypoints[wpToLink].childcount] = level.wpToLink;
            level.waypoints[wpToLink].childcount++;
      
            iprintln("Waypoint " + wpToLink + " Linked to " + level.wpToLink);
            level.wpToLink = -1;
        }
        else //otherwise store the first link point
        {
            level.wpToLink = wpToLink;
            iprintln(&"DEBUG_WAYPOINT_LINK_STARTED");
        }
    }
    else
    {
        level.wpToLink = -1;
        iprintln(&"DEBUG_WAYPOINT_LINK_CANCEL");
    }
}

//Breaks the link between two waypoints
UnLinkWaypoint(pos)
{
    //dont spam linkage
    if((gettime()-level.linkSpamTimer) < 1000)
    {
        return;
    }
    level.linkSpamTimer = gettime();
  
    wpToLink = -1;
  
    for(i = 0; i < level.waypointCount; i++)
    {
        distance = distance(level.waypoints[i].origin, pos);
    
        if(distance <= 30.0)
        {
            wpToLink = i;
            break;
        }
    }
  
    //if the nearest waypoint is valid
    if(wpToLink != -1)
    {
        //if we have already pressed link on another waypoint, then break the link
        if(level.wpToLink != -1 && level.wpToLink != wpToLink)
        {
            //do first waypoint
            for(i = 0; i < level.waypoints[level.wpToLink].childCount; i++)
            {
                if(level.waypoints[level.wpToLink].children[i] == wpToLink)
                {
                    //shuffle list down
                    for(c = i; c < level.waypoints[level.wpToLink].childCount-1; c++)
                    {
                        level.waypoints[level.wpToLink].children[c] = level.waypoints[level.wpToLink].children[c+1];
                    }
                    level.waypoints[level.wpToLink].childCount--;
                    break;
                }
            }
      
            //do second waypoint  
            for(i = 0; i < level.waypoints[wpToLink].childCount; i++)
            {
                if(level.waypoints[wpToLink].children[i] == level.wpToLink)
                {
                    //shuffle list down
                    for(c = i; c < level.waypoints[wpToLink].childCount-1; c++)
                    {
                        level.waypoints[wpToLink].children[c] = level.waypoints[wpToLink].children[c+1];
                    }
                    level.waypoints[wpToLink].childCount--;
                    break;
                }
            }
      
            iprintln("Waypoint " + wpToLink + " Broken to " + level.wpToLink);
            level.wpToLink = -1;
        }
        else //otherwise store the first link point
        {
            level.wpToLink = wpToLink;
            iprintln("Waypoint De-Link Started");
        }
    }
    else
    {
        level.wpToLink = -1;
        iprintln("Waypoint De-Link Cancelled");
    }
}

// Saves waypoints out to a file
SaveStaticWaypoints()
{
	if((gettime()-level.saveSpamTimer) < 1500)
	{
		return;
	}
	level.saveSpamTimer = gettime();

	setDvar("logfile", 1);

	mapname = tolower(getDvar("mapname"));
	filename = mapname + "_waypoints.gsc";

	info = [];
	info[0] = "// =========================================================================================";
	info[1] = "// File Name = '" + filename + "'";
	info[2] = "// Map Name  = '" + mapname + "'";
	info[3] = "// =========================================================================================";
	info[4] = "// ";
	info[5] = "// This is an auto generated script file created by the PeZBOT Mod - DO NOT MODIFY!";
	info[6] = "// ";
	info[7] = "// =========================================================================================";
	info[8] = "// ";
	info[9] = "// This file contains the waypoints for the map '" + mapname + "'.";	
	info[10] = "// ";
	info[11] = "// You now need to save this file as the file name at the top of this file.";
	info[12] = "// in the 'waypoint.iwd' file in a folder called the same as the map name.";
	info[13] = "// Delete the first two lines of this file and the 'Dvar set logfile 0' at the end of the file.";
	info[14] = "// Create the new folder if you havent already done so and rename it to the map name.";
	info[15] = "// So - new_waypoints.iwd/" + filename;
	info[16] = "// ";
	info[17] = "// you now need to edit the file 'select_map.gsc' in the btd_waypoints folder if you havent already.";
	info[18] = "// just follow the instructions at the top of the file. you will need to add the following code.";
	info[19] = "// I couldnt output double quotes to file so replace the single quotes with double quotes.";
	info[20] = "// Also i couldnt output back slashs to file so replace the forward slashs with back slashs.";
	info[21] = "/*";
	info[22] = " ";
	info[23] = "    else if(mapname == '"+ mapname +"')";
	info[24] = "    {";
	info[25] = "        thread Waypoints/" + mapname + "_waypoints::load_waypoints();";
	info[26] = "    }";
	info[27] = " ";
	info[28] = "*/ ";
	info[29] = "// =========================================================================================";
	info[30] = " ";	
	
	for(i = 0; i < info.size; i++)
	{
		println(info[i]);
	}
	
	scriptstart = [];
	scriptstart[0] = "load_waypoints()";
	scriptstart[1] = "{";
	
	for(i = 0; i < scriptstart.size; i++)
	{
		println(scriptstart[i]);
	}

	for(w = 0; w < level.waypointCount; w++)
	{
		waypointstruct = "    level.waypoints[" + w + "] = spawnstruct();";
		println(waypointstruct);
	
		waypointstring = "    level.waypoints[" + w + "].origin = "+ "(" + level.waypoints[w].origin[0] + "," + level.waypoints[w].origin[1] + "," + level.waypoints[w].origin[2] + ");";
		println(waypointstring);

		waypointtype = "    level.waypoints[" + w + "].type = " + "\"" + level.waypoints[w].type + "\"" + ";";
		println(waypointtype);
		
		waypointchild = "    level.waypoints[" + w + "].childCount = " + level.waypoints[w].childCount + ";";
		println(waypointchild);

		for(c = 0; c < level.waypoints[w].childCount; c++)
		{
			childstring = "    level.waypoints[" + w + "].children[" + c + "] = " + level.waypoints[w].children[c] + ";";
			println(childstring);      
		}
		
		if(level.waypoints[w].type == "climb" || level.waypoints[w].type == "mantle" || level.waypoints[w].type == "jump" || level.waypoints[w].type == "plant")
		{
		    waypointangle = "    level.waypoints[" + w + "].angles = " + level.waypoints[w].angles + ";";
			println(waypointangle);
		}
		
		if(level.waypoints[w].type == "climb" || level.waypoints[w].type == "mantle" || level.waypoints[w].type == "plant")
		{
		waypointusestate = "    level.waypoints[" + w + "].use = true;";
		println(waypointusestate);
		}
	}
	
	scriptmiddle = [];
	scriptmiddle[0] = " ";
	scriptmiddle[1] = "    level.waypointCount = level.waypoints.size;";
	scriptmiddle[2] = " ";
	
	for(i = 0; i < scriptmiddle.size; i++)
	{
		println(scriptmiddle[i]);
	}
	
	if(isdefined(level.killpoints))
	{
		for(x = 0; x < level.killpointCount; x++)
		{
			waypointstruct = "    level.killpoints[" + x + "] = spawnstruct();";
			println(waypointstruct);
		
			waypointstring = "    level.killpoints[" + x + "].origin = "+ "(" + level.killpoints[x].origin[0] + "," + level.killpoints[x].origin[1] + "," + level.killpoints[x].origin[2] + ");";
			println(waypointstring);
	
			waypointtype = "    level.killpoints[" + x + "].type = " + "\"" + level.killpoints[x].type + "\"" + ";";
			println(waypointtype);
			
			waypointchild = "    level.killpoints[" + x + "].childCount = " + level.killpoints[x].childCount + ";";
			println(waypointchild);
			
			for(d = 0; d < level.killpoints[x].childCount; d++)
			{
				childstring = "    level.killpoints[" + x + "].children[" + d + "] = " + level.killpoints[x].children[d] + ";";
				println(childstring);      
			}	
		}
	}
	
	scriptend = [];
	
	if(isdefined(level.killpoints))
	{
	    scriptend[0] = " ";
		scriptend[1] = "    level.killpointCount = level.killpoints.size;";
	    scriptend[2] = "}";
	}
	else
	{
	   scriptend[0] = "}";
	}
	
	for(i = 0; i < scriptend.size; i++)
	{
		println(scriptend[i]);
	}

	setDvar("logfile", 0);
  
	wait 1;
	iprintlnBold("^0Waypoints Outputted To Console Log In Mod Folder");
	wait 1;
	iprintlnBold("^0Close Game & Follow Instructions In File");

}

// Rank up
XPCheat()
{
	wait 5;
	
	for(;;)
	{
		if(getdvarInt("svr_pezbots_XPCheat") > 0)
			break;
		wait 1;
	}

	for(;;)
	{
	    level.players[0] thread maps\mp\gametypes\_rank::giveRankXP( "kill", 100 );
	    if(level.players[0].pers["rank"] >= 54)
	    break;
	    wait 0.05; 
	}

	keys = getArrayKeys( level.challengeInfo );
	println("challengeInfo keys size = " + keys.size);
	for(i=0; i < keys.size; i++)
	{
		if ( level.challengeInfo[keys[ i ]]["camo"] != "" )
		{
			level.players[0] maps\mp\gametypes\_rank::unlockCamo( level.challengeInfo[keys[ i ]]["camo"] );
		    println("Unlocked - " + keys[ i ] + " camo");
        }
    
		if ( level.challengeInfo[keys[ i ]]["attachment"] != "" )
		{
			level.players[0] maps\mp\gametypes\_rank::unlockAttachment( level.challengeInfo[keys[ i ]]["attachment"] );
		    println("Unlocked - " + keys[ i ] + " attachment");
	    }
	     
	    wait 0.05; 
	}	
	
    setdvar("svr_pezbots_XPCheat", 0);
  
    thread XPCheat();
}

// start in normal mode
StartNormal()
{
	wait 5;
    testclients = [];
	for(;;)
	{
		if(getdvarInt("svr_pezbots_axis") > 0 || getdvarInt("svr_pezbots_allies") > 0 || getdvarInt("svr_pezbots") > 0)
			break;
		wait 1;
	}

	testclients = getdvarInt("svr_pezbots");

    // Revival: reserva slots ocupados por jugadores y limita el spawn de bots a sv_maxclients.
    availableBotSlots = getdvarInt("sv_maxclients") - level.players.size;
    if(availableBotSlots < 0)
    {
        availableBotSlots = 0;
    }
    if(testclients > availableBotSlots)
    {
        testclients = availableBotSlots;
    }
	
	if(testclients > 0)
	{
		for(i = 0; i < testclients; i++)
		{
			ent[i] = addtestclient();
	
			if (!isdefined(ent[i])) 
			{
				println("Could not add test client");
				wait 1;
				continue;
			}
		
			ent[i].pers["isBot"] = true;
			ent[i].bIsBot = true;
			ent[i] freezecontrols(true);
			ent[i] thread TestClient("autoassign");	
			
			wait randomfloatrange(0.1, 0.3);
		}
	}
	else
	{
		testclients_axis = getdvarInt("svr_pezbots_axis");
		
		for(i = 0; i < testclients_axis; i++)
		{
			ent[i] = addtestclient();
	
			if (!isdefined(ent[i])) 
			{
				println("Could not add test client");
				wait 1;
				continue;
			}
		
			ent[i].pers["isBot"] = true;
			ent[i].bIsBot = true;
			ent[i] freezecontrols(true);
			ent[i] thread TestClient("axis");
			
			wait randomfloatrange(0.1, 0.3);
		}
		
		testclients_allies = getdvarInt("svr_pezbots_allies");
		
		for(i = 0; i < testclients_allies; i++)
		{
			ent[i] = addtestclient();
	
			if (!isdefined(ent[i])) 
			{
				println("Could not add test client");
				wait 1;
				continue;
			}
		
			ent[i].pers["isBot"] = true;
			ent[i].bIsBot = true;
			ent[i] freezecontrols(true);
			ent[i] thread TestClient("allies");	
			
			wait randomfloatrange(0.1, 0.3);
		}
	}
	
	setDvar( "svr_pezbots", 0 );
	setDvar( "svr_pezbots_allies", 0 );
	setDvar( "svr_pezbots_axis", 0 );
	thread StartNormal();
}

TestClient(team)
{
	self endon( "disconnect" );

	while(!isdefined(self.pers["team"]))
		wait .05;

	self notify("menuresponse", game["menu_team"], team);
	wait 0.5;
    model = "model_assault";
    rnd = 5;
	self.pers["model_assault"] = undefined;
	self.pers["model_support"] = undefined;
	self.pers["model_specops"] = undefined;
	self.pers["model_velinda"] = undefined;
	self.pers["model_sniper"] = undefined;
	self.pers["model_recon"] = undefined;
	self.pers["model_price"] = undefined;
	self.pers["model_urbansniper"] = undefined;
	self.pers["model_zakhaev"] = undefined;
	self.pers["model_alasad"] = undefined;
	self.pers["model_farmer"] = undefined;
	
    class = "assault_mp";
    classPicked = getdvarint("svr_pezbots_classPicker");
	switch(randomInt(5))
	{
		case 0:		class = "assault_mp";      break;	
		case 1:		class = "specops_mp";	    break;
		case 2:		class = "heavygunner_mp";	break;
		case 3:		class = "demolitions_mp";	break;
		case 4:		class = "sniper_mp";       break;
	}

	if( self.pers["team"] == "allies")
	{
	    if (getdvar("scr_modeltype") == "desert")
	    {
		    switch(randomInt(5))
			{
				case 0:	    model = "model_assault";	break;	
				case 1:	    model = "model_specops";	break;
				case 2:		model = "model_recon";	    break;
				case 3:		model = "model_support";	break;
				case 4:		model = "model_sniper";	    break;
			}
		}
		if (getdvar("scr_modeltype") == "urban" || getdvar("scr_modeltype") == "woodland")
	    {
		    if(getdvar("svr_pezbots_modelchoice") == "1") rnd = 6;
			else rnd = 5;
			switch(randomInt(rnd))
			{
				case 0:	    model = "model_assault";	break;	
				case 1:	    model = "model_specops";	break;
				case 2:		model = "model_recon";	    break;
				case 3:		model = "model_support";	break;
				case 4:		model = "model_sniper";	    break;
				case 5:		model = "model_price";	    break;
			}
		}
	}
	else
	{
	    if (getdvar("scr_modeltype") == "desert")
	    {
		    if(getdvar("svr_pezbots_modelchoice") == "1") rnd = 7;
			else rnd = 5;
			switch(randomInt(rnd))
			{
				case 0:	    model = "model_assault";	break;	
				case 1:	    model = "model_specops";	break;
				case 2:		model = "model_recon";	    break;
				case 3:		model = "model_support";	break;
				case 4:		model = "model_sniper";	    break;
				case 5:		model = "model_zakhaev";	break;
				case 6:		model = "model_alasad";	    break;
			}
		}
		if (getdvar("scr_modeltype") == "urban")
	    {
		    if(getdvar("svr_pezbots_modelchoice") == "1") rnd = 8;
			else rnd = 5;
			switch(randomInt(rnd))
			{
				case 0:	    model = "model_assault";	break;	
				case 1:	    model = "model_specops";	break;
				case 2:		model = "model_recon";	    break;
				case 3:		model = "model_support";	break;
				case 4:		model = "model_sniper";	    break;
				case 5:		model = "model_urbansniper";break;
				case 6:		model = "model_zakhaev";	break;
				case 7:		model = "model_alasad";	    break;
			}
		}
		if (getdvar("scr_modeltype") == "woodland")
	    {
		    if(getdvar("svr_pezbots_modelchoice") == "1") rnd = 9;
			else rnd = 5;
			switch(randomInt(rnd))
			{
				case 0:	    model = "model_assault";	break;	
				case 1:	    model = "model_specops";	break;
				case 2:		model = "model_recon";	    break;
				case 3:		model = "model_support";	break;
				case 4:		model = "model_sniper";	    break;
				case 5:		model = "model_urbansniper";break;
				case 6:		model = "model_zakhaev";	break;
				case 7:		model = "model_alasad";	    break;
				case 8:		model = "model_farmer";	    break;
			}
		}
	}
	
	self.pers[model] = true;

	classPicked++;
	if(classPicked > 4)
	{
	    classPicked = 0;
	}
	setdvar("svr_pezbots_classPicker", classPicked);
	
	println("Picked Class " + class);
	
    self.weaponPrefix = "ak47_mp";
 	self PickRandomActualWeapon();

    self notify("menuresponse", "changeclass", class);

    self waittill("spawned_player");
	
	self.selectedClass = true;
	
	rank = randomIntRange(1, 55);
	self SetRank(rank);
	self.pers["rank"] = rank;
	
if(getDvar("scr_game_perks") == "1" )
if(getDvar("svr_pezbots_useperks") == "1")
{
    // PeZBOT 012p - Weighted bot perk distribution.
    // Assign one combat perk per bot instead of universal perk stacking.
    perkRoll = randomInt(100);

    if(perkRoll < 20)
        self.pezAssignedPerk = "specialty_bulletdamage";       // Stopping Power - 20%
    else if(perkRoll < 40)
        self.pezAssignedPerk = "specialty_armorvest";          // Juggernaut - 20%
    else if(perkRoll < 60)
        self.pezAssignedPerk = "specialty_gpsjammer";          // UAV Jammer - 20%
    else if(perkRoll < 80)
        self.pezAssignedPerk = "specialty_explosivedamage";    // Sonic Boom - 20%
    else
        self.pezAssignedPerk = "specialty_bulletpenetration";  // Deep Impact - 20%

    self setPerk(self.pezAssignedPerk);
}

// 013p: compensa la dispersion de cadera (hipfire) en skill medio/alto para acercarla al ADS humano
if(getdvarFloat("svr_pezbots_skill") >= 0.5)
    self setPerk("specialty_bulletaccuracy");

	if (getdvar("svr_pezbots_playstyle") == "2")
	{
	    if(randomInt(3) != 0)
		{
			self.botCrouchObj = 500;
			self.botwalkspeed = 8.5;
			self.botRunDist = 350;
	    }
		else
		{
			self.botCrouchObj = 1200;
			self.botwalkspeed = 8.0;
			self.botRunDist = 550;
		}
	}
	else
	{
	    self.botCrouchObj = level.botCrouchObj;
		self.botwalkspeed = level.botwalkspeed;
		self.botRunDist = level.botRunDist;
	}
	
	self thread PeZBOTMainLoop();	
}

// picks a random actual weapon
PickRandomActualWeapon()
{
    weaponCount = int(TableLookup("weapons/mp/PeZBOT_WeaponDefs.csv", 0, 0, 2));

    randomWeapon = 1 + randomintrange(0, weaponCount+1); //esto es correcto y no causa error Off-by-one
  
    self.actualWeapon = TableLookup("weapons/mp/PeZBOT_WeaponDefs.csv", 0, randomWeapon, 1);
    self.maxEngageRange = int(TableLookup("weapons/mp/PeZBOT_WeaponDefs.csv", 0, randomWeapon, 2));
}

// this spams weapon changes so they actually take effect.. sheesh!
AnimSpam()
{
/*	self endon("disconnect");
	while(1)
	{
		if(self.bSpamAnims && self.bShooting == false)
		{
		    self TakeAllWeapons();
	
		    //build actual weapon string name
		    self.pers["weapon"] = self.animWeapon;
		    self giveweapon(self.pers["weapon"]);
	//      self givemaxammo(self.pers["weapon"]);
		    self SetWeaponAmmoClip(self.pers["weapon"], 30);
		    self SetWeaponAmmoStock(self.pers["weapon"], 0);
		    self setspawnweapon(self.pers["weapon"]);
			self switchtoweapon(self.pers["weapon"]);
		}
	
		wait 0.1;
	}
*/
}

// weapon // current weapon
// stance // stand, crouch, prone
// movementType // idle, walk, run, back, left, right, fire
SetAnim(weapon, stance, movementType)
{

  if(self.bShooting == true)
  {
    return;
  }

    newWeapon = weapon + "_pezbot_" + stance + "_" + movementType;
    self.animWeapon = newWeapon;
    self.bSpamAnims = true;
    switch(movementType)
    {
        case "melee":
        case "grenade":
        self.bSpamAnims = false;
        break;
      
        default:
        self.bSpamAnims = true;
        break;
    };

// 013p: omite reequipar si el arma ya esta en mano (SetAnim corre cada x s).
    if(isDefined(self.pers["weapon"]) && self.pers["weapon"] == newWeapon && self GetCurrentWeapon() == newWeapon)
    {
        return;
    }
  
    if(isdefined(self.pers["weapon"]))
    {
        self takeweapon(self.pers["weapon"]);
    }

    self TakeAllWeapons();

    //build actual weapon string name
    self.pers["weapon"] = newWeapon;
    self giveweapon(self.pers["weapon"]);
	stockMax = WeaponMaxAmmo( self.pers["weapon"] );
    self SetWeaponAmmoClip(self.pers["weapon"], 30);
    if(movementType == "grenade")
    {
        self SetWeaponAmmoStock(self.pers["weapon"], 2);
    }
    else
    {
        self SetWeaponAmmoStock(self.pers["weapon"], stockMax);
    }
    self setspawnweapon(self.pers["weapon"]);
	self switchtoweapon(self.pers["weapon"]);
}

VectorCross( v1, v2 )
{
	return ( v1[1]*v2[2] - v1[2]*v2[1], v1[2]*v2[0] - v1[0]*v2[2], v1[0]*v2[1] - v1[1]*v2[0] );
}

// offsets the eye pos a bit higher
GetEyePos()
{
    return (self getEye() + (0,0,4));
}

// IsFacingAtTarget
IsFacingAtTarget(target)
{
    if(!isDefined(target))
    {
        return false;
    }

    dirToTarget = VectorNormalize(target GetEyePos() - self GetEyePos());
    forward = AnglesToForward(self GetPlayerAngles());
    dot = vectordot(dirToTarget, forward);

    minDot = 0.975; // ~12.8 grados de tolerancia en media/larga distancia
    if(DistanceSquared(self.origin, target.origin) < 32400)
        minDot = 0.92; // ~23 grados en combate muy cercano (hipfire CQC)

    if(dot > minDot)
    {
        return true;
    }

    return false;
}

// CanSeeTarget
CanSeeTarget()
{
    if(!isDefined(self.bestTarget) || self.bestTarget PezAI_IsSpawnProtected())
    {
        self.rememberedTarget = undefined;
        return false;
    }

    //can't see sh!t  
    if(self maps\mp\_flashgrenades::isFlashbanged())
    {
//      print3d(self.origin, "flashed", (1,0,0), 2);
        return false;
    }
  
    // 013p: IA mejorada (vision real cada 100ms, memoria corta, aviso al equipo)
    if(isDefined(level.pezSmart) && level.pezSmart)
    {
        return self PezAI_CanSeeTargetSmart();
    }

    dot = 1.0;
  
    if((gettime()-self.fTargetMemory) < 3000 &&	(isdefined(self.rememberedTarget) && self.rememberedTarget == self.bestTarget && self.rememberedTarget.sessionstate == "playing"))
    {
        return true;
    }
    else
    {
        self.rememberedTarget = undefined;
    }
  
    //if nearest target hasn't attacked me, check to see if it's in front of me
    if(!AttackedMe(self.bestTarget))
    {
        targetPos = self.bestTarget GetEyePos();
        eyePos = self GetEyePos();
        fwdDir = anglestoforward(self getplayerangles());
        dirToTarget = vectorNormalize(targetPos-eyePos);
        dot = vectorDot(fwdDir, dirToTarget);
    }
  
    //try see through smoke
    if(!SmokeTrace(self GetEyePos(), self.bestTarget GetEyePos()))
    {
        return false;
    }
  
    //in front of us and is being obvious
    if(dot > 0.25 && self.bestTarget IsBeingObvious(self))
    {
        //do a ray to see if we can see the target
        visTrace = bullettrace(self GetEyePos(), self.bestTarget GetEyePos(), false, self);
        if(visTrace["fraction"] == 1)
        {
            if(CanDebugDraw())
            {
                line(self GetEyePos(), visTrace["position"], (0,1.0,0));
            }
            self.fTargetMemory = gettime(); //remember target
            self.rememberedTarget = self.bestTarget;
            return true;
        }
        else
        {
            if(CanDebugDraw())
            {
                line(self GetEyePos(), visTrace["position"], (1,0,0));            
            }
            return false;
        }
    }
  
    return false;
}

// Devuelve true si el objetivo se delata (disparo, velocidad > x segun skill, etc.).
IsBeingObvious(obviousTo)
{
    if(isdefined(self.hasChopperTarget) && self.hasChopperTarget == true)
	{
	    return true;
	}
  
  // 013p: distancias al cuadrado (mismas reglas de obviedad que la original).
    obviousDistSq = DistanceSquared(obviousTo.origin, self.origin);

    //a quemarropa siempre es obvio independientemente del rango del arma
    if(obviousDistSq < (350.0 * 350.0))
    {
        return true;
    }

    //check obvious distance agains maxEnageRange
    if(isDefined(obviousTo.maxEngageRange) && obviousDistSq > (obviousTo.maxEngageRange * obviousTo.maxEngageRange))
    {
        return false;
    }

    //close enough already we should definately be obvious
    if(obviousDistSq < (1600.0 * 1600.0))
    {
        return true;    
    }

    if(isdefined(self.bIsBot))
    {
        if(isdefined(self.bThrowingGrenade) && self.bThrowingGrenade || isdefined(self.bShooting) && self.bShooting)
        {
            return true;
        }
    }
    else
    {
        if(self AttackButtonPressed())
        {
            return true;
        }
    }
  
    if(isdefined(self.fVelSquared))
    {
        if(self.fVelSquared > (4.0*4.0))
        {
            return true;
        }
    }

  return false;
}

// CanSee a player?
CanSee(target)
{

    if(self maps\mp\_flashgrenades::isFlashbanged())
    {
        return false;
    }

    //do a ray to see if we can see the target
    visTrace = bullettrace(self GetEyePos(), target GetEyePos(), false, self);
    if(visTrace["fraction"] == 1)
    {
        if(CanDebugDraw())
        {
            line(self GetEyePos(), visTrace["position"], (1,7,0));
        }
        return true;
    }
    else
    {
        if(CanDebugDraw())
        {
            line(self GetEyePos(), visTrace["position"], (1,0,0));            
        }
        return false;
    }
}

// CanSee a position
CanSeePos(target)
{
    if(self maps\mp\_flashgrenades::isFlashbanged())
    {
        return false;
    }

    //do a ray to see if we can see the target
    visTrace = bullettrace(self GetEyePos(), target, false, self);
    if(visTrace["fraction"] == 1)
    {
        if(CanDebugDraw())
        {
            line(self GetEyePos(), visTrace["position"], (1,7,0));
        }
        return true;
    }
    else
    {
        if(CanDebugDraw())
        {
            line(self GetEyePos(), visTrace["position"], (1,0,0));            
        }
        return false;
    }
}

// snaffled from gametypes/dom.gsc
getFlagTeam()
{
	return self.useObj maps\mp\gametypes\_gameobjects::getOwnerTeam();
}

// process commands from other players
ProcessCommands()
{
	self endon( "disconnect" );
	
    while(1)
    {
        players = level.players;
    
        bActionTaken = false;
        for(i = 0; i < players.size; i++)
        { 
            takeAction = "none";
            player = players[i];
            if(player != self && self IsEnemy(player) != true && isDefined(player.commandIssued) && player.commandIssued != "-1")
            {
                //work out what action to take
	            switch(player.commandIssued)		
	            {
		            case "1": //"Follow Me!";
		            if(DistanceSquared(self.origin, player.origin) < (2000*2000))
		            {
		                takeAction = "follow";
		            }
		            else
		            {
      	                //self maps\mp\gametypes\_quickmessages::quickresponses("2");
		            }
			        break;

		            case "2": //"Move in!";
		            takeAction = "movein";
			        break;

		            case "3": //"Fall back!";
			        break;

		            case "4": //"Suppressing fire!";
		            //cant change suppressing fire target while suppressing, must stop first
		            if(isDefined(self.bSuppressingFire) && self.bSuppressingFire == false)
		            {
		                if(DistanceSquared(self.origin, player.origin) < (1000*1000))
		                {
  		                    takeAction = "suppress";
  		                }
  		            }
			        break;

		            case "5": //"Attack left flank!";
			        break;

		            case "6": //"Attack right flank!";
			        break;

		            case "7": //"Hold this position!";
                    takeAction = "holdposition";
                    break;
	            }
            }
      
            //do what we're told to do
	        switch(takeAction)
	        {
	            case "follow":
	                self.bFollowTheLeader = true;
 	                self.bSuppressingFire = false;
			        self.bHoldPosition = false;
	                self.leader = player;
	                bActionTaken = true;
                    self BotGoal_ClearGoals();
	                break;
	        
	            case "movein":
	                self.bFollowTheLeader = false;
 	                self.bSuppressingFire = false;
			        self.bHoldPosition = false;
	                bActionTaken = true;
	                self.state = "combat";
                    self BotGoal_ClearGoals();
	                break;
			
		        case "holdposition":
                    self.bFollowTheLeader = false;
                    self.bSuppressingFire = false;
			        self.bHoldPosition = true;
                    bActionTaken = true;
                    self.state = "idle";
                    self BotGoal_ClearGoals();
                    break;
	        
	            case "suppress":
	                self.bFollowTheLeader = false;
	                self.bSuppressingFire = true;
			        self.bHoldPosition = false;
	                self.leader = player;
	                bActionTaken = true;
	                from = self.leader.origin + (0,0,50);
	                to = from + (anglestoforward(self.leader getplayerangles())*5000);
	                trace = bulletTrace(from, to, true, self.leader);
	                self.suppressTarget = trace["position"];
	                if(isDefined(trace["normal"]))
	                {
	                    self.suppressTarget = self.suppressTarget + (trace["normal"] * 30);
	                }

                    self BotGoal_ClearGoals();
	        };
	    
	        if(bActionTaken)
	        {
	            //self maps\mp\gametypes\_quickmessages::quickresponses("1");
	            break;
	        }
        }
        wait 0.2;
    }
}

  // Revival: investiga la ultima posicion conocida de un atacante reciente; devuelve true si toma prioridad.
TryDamageMemoryPursuit()
{
    if(!isDefined(self.revivalLastAttackerTime) || self.revivalLastAttackerTime <= 0)
    {
        return false;
    }

    if(isDefined(self.revivalLastAttacker) && self.revivalLastAttacker PezAI_IsSpawnProtected())
    {
        self.revivalLastAttacker = undefined;
        self.revivalLastAttackerPos = undefined;
        self.revivalLastAttackerTime = 0;
        return false;
    }

    // Keep the reaction short so objective play still wins over old information.
    if((gettime() - self.revivalLastAttackerTime) > 4500)
    {
        self.revivalLastAttacker = undefined;
        self.revivalLastAttackerPos = undefined;
        self.revivalLastAttackerTime = 0;
        
        return false;
    }

    if(!isDefined(self.revivalLastAttackerPos))
    {
        return false;
    }

    // Never interrupt an active S&D/Sabotage plant/defuse interaction.
    if(isDefined(self.bombActionTimer) && self.bombActionTimer != 0)
    {
        return false;
    }

    attackerVisible = false;
    if(isDefined(self.revivalLastAttacker) && isDefined(self.revivalLastAttacker.sessionstate) && self.revivalLastAttacker.sessionstate == "playing")
    {
        if(self IsEnemy(self.revivalLastAttacker))
        {
            attackerVisible = self PezAI_CanSeeCached(self.revivalLastAttacker);
        }
    }

    // Once visible, normal TargetBestEnemy/combat behavior is better than pursuit memory.
    if(attackerVisible)
    {
        return false;
    }

    investigatePos = self.revivalLastAttackerPos;
    if(isDefined(level.waypoints) && level.waypointCount > 0)
    {
        investigateWp = GetNearestStaticWaypoint(investigatePos);
        if(isDefined(investigateWp) && investigateWp >= 0 && investigateWp < level.waypointCount)
        {
            investigatePos = level.waypoints[investigateWp].origin;
        }
    }

    // Reaching the remembered area ends the investigation rather than causing orbiting.
    if(DistanceSquared(self.origin, investigatePos) < (150 * 150))
    {
        self.revivalLastAttacker = undefined;
        self.revivalLastAttackerPos = undefined;
        self.revivalLastAttackerTime = 0;
        return false;
    }

    self SetObjectivePos(investigatePos);
    self PathToObjective();
    return true;
}

// Try play the current game type
TryPlayGame()
{
    // clear movein commands from leader if we have called it last frame
    if(isDefined(self.leader) && isDefined(self.bFollowTheLeader))
    {
        if(self.bFollowTheLeader == false && isDefined(self.leader.commandIssued) && self.leader.commandIssued == "2")
        {
            self.leader.commandIssued = "-1";
        }
    }

    // suppressing fire
    if(isDefined(self.bSuppressingFire) && self.bSuppressingFire && isDefined(self.leader) && isAlive(self.leader) && isDefined(self.suppressTarget))
    {
        // can see the target or close enough to the leader..
        if(self CanSeePos(self.suppressTarget) || DistanceSquared(self.origin, self.leader.origin) <= (300*300))
        {
            if(self.state != "suppressingFire")
            {
                self BotGoal_ClearGoals();
            }
            self.state = "suppressingFire";
        }
        else // cant see target, so move to leader, he must be able to see it to have issued the command
        {
            self.state = "followTheLeader";
            self.vObjectivePos = self.leader.origin;
            self BotGoal_EnterGoal("DynWaypointFollowGoal");
        }
    }
    // Follow the leader
    else if(isDefined(self.bFollowTheLeader) && self.bFollowTheLeader && isDefined(self.leader) && isAlive(self.leader))
    {
        leaderDistance = DistanceSquared(self.origin, self.leader.origin);
        // too far away from leader
        if(leaderDistance > (1000*1000))
        {
            self.bFollowTheLeader = false;
            self BotGoal_ClearGoals();
        }
        else if(leaderDistance > (200*200))
        {
            self.state = "followTheLeader";
            self.vObjectivePos = self.leader.origin;
            self BotGoal_EnterGoal("DynWaypointFollowGoal");
        }
    }
    // Hold position
    else if(isDefined(self.bHoldPosition) && self.bHoldPosition && isDefined(self.leader) && isAlive(self.leader))
    {
        if(self.state != "idle")
        {
            self BotGoal_ClearGoals();
        }
        self.state = "idle";
        self.vObjectivePos = self.origin;
    }
    // Revival 0.0.26-test: if recently hit by an unseen enemy, briefly investigate
    // the attacker's last known waypoint before returning to normal gametype logic.
    else if(self TryDamageMemoryPursuit())
    {
        return;
    }
    // Domination
    else if(level.gametype == "dom")
    {
        if(self.state != "dom")
        {
            self BotGoal_ClearGoals();
        }
        self.state = "dom";
        level.minDistToObj = 1000;
    }
    // Headquarters
    else if(level.gametype == "koth")
    {
        if(self.state != "koth")
        {
            self BotGoal_ClearGoals();
        }
        self.state = "koth";
        level.minDistToObj = 1000;
    }
    // Search and Destroy
    else if(level.gametype == "sd")
    {
        if(self.state != "sd")
        {
            self BotGoal_ClearGoals();
        }
        self.state = "sd";
        level.minDistToObj = 1000;
    }
    // Sabotage
    else if(level.gametype == "sab")
    {
        if(self.state != "sab")
        {
            self BotGoal_ClearGoals();
        }
        self.state = "sab";
        level.minDistToObj = 1000;
    }
    // Deathmatch / Team Deathmatch
    else if(level.gametype == "dm" || level.gametype == "war")
    {
        if(isDefined(self.bestTarget))
        {
            // use position of nearest waypoint so not as to go wandering off
            // zombie mods probably want to just set the objective pos as self.bestTarget.origin so they can get into melee range
            self PezAI_HuntBestTarget();
        }
        else
        {
            // Revival: en TDM/FFA sin enemigo cercano, explora hacia un waypoint de presion para no acampar en spawn.
            self TryForwardPressure();
        }
        level.minDistToObj = 200;
    }
}

// Revival 0.0.29-test - Human Frontline Guidance
RefreshHumanFrontlineGuide()
{
    // Human guidance is intentionally team-only. In FFA the human is an enemy,
    // so using their position as a strategic guide would become unfair tracking.
    if(level.gametype != "war")
        return false;

    if(!isDefined(level.players) || level.players.size <= 0)
        return false;

    if(!isDefined(self.pers["team"]))
        return false;

    if(!isDefined(self.revivalHumanGuideWp))
        self.revivalHumanGuideWp = -1;
    if(!isDefined(self.revivalHumanGuideUntil))
        self.revivalHumanGuideUntil = 0;
    if(!isDefined(self.revivalHumanGuideNextCheck))
        self.revivalHumanGuideNextCheck = 0;
    if(!isDefined(self.revivalHumanGuideStrength))
        self.revivalHumanGuideStrength = 0.0;

    now = gettime();

    // Keep an accepted sector for a few seconds instead of reading the human's
    // live position every frame. This prevents literal follow-the-player motion.
    if(self.revivalHumanGuideWp >= 0 && self.revivalHumanGuideWp < level.waypointCount && now < self.revivalHumanGuideUntil)
        return true;

    if(now < self.revivalHumanGuideNextCheck)
        return false;

    self.revivalHumanGuideNextCheck = now + randomIntRange(2800, 4800);
    self.revivalHumanGuideWp = -1;
    self.revivalHumanGuidePos = undefined;
    self.revivalHumanGuideStrength = 0.0;

    // Guards respond less often; pushers/explorers are more likely to treat the
    // human advance as a temporary indication of where the team's frontline is.
    guideChance = 58;
    if(isDefined(self.revivalPushRole))
    {
        if(self.revivalPushRole == 0)
            guideChance = 34;
        else if(self.revivalPushRole == 2)
            guideChance = 72;
    }

    if(randomInt(100) >= guideChance)
        return false;

    human = undefined;
    nearestHumanDist = 999999999.0;

    for(hp = 0; hp < level.players.size; hp++)
    {
        candidateHuman = level.players[hp];
        if(!isDefined(candidateHuman))
            continue;

        if(isDefined(candidateHuman.bIsBot) && candidateHuman.bIsBot)
            continue;

        if(!isDefined(candidateHuman.sessionstate) || candidateHuman.sessionstate != "playing")
            continue;

        if(!isDefined(candidateHuman.pers["team"]) || candidateHuman.pers["team"] != self.pers["team"])
            continue;

        d = DistanceSquared(self.origin, candidateHuman.origin);
        if(d < nearestHumanDist)
        {
            nearestHumanDist = d;
            human = candidateHuman;
        }
    }

    if(!isDefined(human))
        return false;

    // If already beside the human, there is no strategic information to gain
    // and this avoids bots clustering around the player.
    if(nearestHumanDist < (325 * 325))
        return false;

    if(!isDefined(self.revivalSpawnOrigin))
        self.revivalSpawnOrigin = self.origin;

    selfProgress = Distance(self.revivalSpawnOrigin, self.origin);
    humanProgress = Distance(self.revivalSpawnOrigin, human.origin);

    // Never drag an already-forward bot substantially backward just because the
    // human respawned or rotated behind it.
    if(humanProgress + 225.0 < selfProgress)
        return false;

    guideWp = GetNearestStaticWaypoint(human.origin);
    if(!isDefined(guideWp) || guideWp < 0 || guideWp >= level.waypointCount)
        return false;

    self.revivalHumanGuideWp = guideWp;
    self.revivalHumanGuidePos = level.waypoints[guideWp].origin;
    self.revivalHumanGuideUntil = now + randomIntRange(4800, 7800);
    self.revivalHumanGuideStrength = randomFloatRange(0.72, 1.0);
    return true;
}

// Revival 0.0.28-test - Forward Pressure / Spawn Escape
TryForwardPressure()
{
    if(!isDefined(level.waypoints) || level.waypointCount <= 0)
        return false;

    if(!isDefined(self.revivalSpawnOrigin))
        self.revivalSpawnOrigin = self.origin;

    if(!isDefined(self.revivalSpawnTime))
        self.revivalSpawnTime = gettime();

    if(!isDefined(self.revivalPushRole))
        self.revivalPushRole = 1;

    if(!isDefined(self.revivalPushTargetWp))
        self.revivalPushTargetWp = -1;

    if(!isDefined(self.revivalPushTargetUntil))
        self.revivalPushTargetUntil = 0;

    now = gettime();
    targetValid = false;

    // Revival: muestrea al companero humano como referencia suave de frente sin seguirlo literalmente.
    humanGuideActive = self RefreshHumanFrontlineGuide();

    if(self.revivalPushTargetWp >= 0 && self.revivalPushTargetWp < level.waypointCount && now < self.revivalPushTargetUntil)
    {
        targetPos = level.waypoints[self.revivalPushTargetWp].origin;
        if(DistanceSquared(self.origin, targetPos) > (220 * 220) && self AnyWaypointCloserToObjectiveThanMe(targetPos))
            targetValid = true;
    }

    if(!targetValid)
    {
        bestWp = -1;
        bestScore = -99999999.0;
        teamForDanger = "";
        if(isDefined(self.pers["team"]))
            teamForDanger = self.pers["team"];

    // x muestras aleatorias; los roles (0..x) ajustan el peso respecto al spawn.
        samples = 12;
        for(pushSample = 0; pushSample < samples; pushSample++)
        {
            candidateWp = randomInt(level.waypointCount);
            candidatePos = level.waypoints[candidateWp].origin;

            spawnDist = Distance(self.revivalSpawnOrigin, candidatePos);
            meDist = Distance(self.origin, candidatePos);

            if(self.revivalPushRole == 0)
                score = (spawnDist * 0.55) - (meDist * 0.12);
            else if(self.revivalPushRole == 2)
                score = (spawnDist * 1.15) - (meDist * 0.04);
            else
                score = (spawnDist * 0.85) - (meDist * 0.08);

            // Avoid immediately selecting congested or recently lethal exits.
            score -= (GetWaypointTraffic(candidateWp) * 140.0);
            score -= (GetRevivalDeathHeat(candidateWp, teamForDanger) * 220.0);

        // Revival: favorece waypoints en el sector avanzado del companero humano.
            if(humanGuideActive && isDefined(self.revivalHumanGuidePos))
            {
                guideDist = Distance(candidatePos, self.revivalHumanGuidePos);

                if(guideDist < 240.0)
                {
                    score -= (320.0 * self.revivalHumanGuideStrength);
                }
                else if(guideDist < 1000.0)
                {
                    score += ((1000.0 - guideDist) * 0.30 * self.revivalHumanGuideStrength);
                }
                else if(guideDist < 1800.0)
                {
                    score += ((1800.0 - guideDist) * 0.08 * self.revivalHumanGuideStrength);
                }
            }

            // Small personality noise keeps otherwise similar candidates split.
            score += randomFloatRange(0.0, 240.0);

            // Do not choose something effectively under our feet.
            if(meDist < 300.0)
                score -= 600.0;

            if(score > bestScore)
            {
                bestScore = score;
                bestWp = candidateWp;
            }
        }

        if(bestWp < 0)
            return false;

        self.revivalPushTargetWp = bestWp;
        self.revivalPushTargetUntil = now + randomIntRange(4500, 8000);
    }

    // Evita quedarse con un destino que coincide con el origen tras SetObjectivePos
    self SetObjectivePos(level.waypoints[self.revivalPushTargetWp].origin);
    if(DistanceSquared(self.origin, self.vObjectivePos) < (120 * 120))
    {
        self.vObjectivePos = level.waypoints[self.revivalPushTargetWp].origin;
    }
    self PathToObjective();
    return true;
}

// Decide whether to follow static waypoints or path dynamically
PathToObjective()
{
    if(self IsStunned())
    {
        return;
    }

    if(Distance(self.origin, self.vObjectivePos) < self.botCrouchObj && self.iShouldCrouch == 1)
    {
        self.stance = "crouch";
    }
    else
    {
        self.stance = "stand";
    }

    if(isDefined(level.waypoints) && level.waypointCount > 0 && self AnyWaypointCloserToObjectiveThanMe(self.vObjectivePos))
    {
        if(self.currentStaticWp == -1)
        {
            nearestWp = GetNearestStaticWaypoint(self.origin);
            if(nearestWp < 0)
            {
                self BotGoal_EnterGoal("DynWaypointFollowGoal");
                return;
            }

            wpPos = level.waypoints[nearestWp].origin;
            wpPos = (wpPos[0], wpPos[1], self.origin[2]);
            dist2D = Distance(self.origin, wpPos);

            enterStaticDist = self.fMoveSpeed + 5.0;
            if(enterStaticDist < 28.0)
                enterStaticDist = 28.0;

            if(dist2D <= enterStaticDist)
            {
                self BotGoal_EnterGoal("StaticWaypointFollowGoal");
            }
            else
            {
                self.vObjectivePos = wpPos;
                self BotGoal_EnterGoal("DynWaypointFollowGoal");
            }
        }
    }
    else
    {
        self BotGoal_EnterGoal("DynWaypointFollowGoal");
    }
}

// Permite a los bots usar rachas (UAV y ataque aereo), descartando el helicoptero.
HardpointUpdate()
{
    self endon("disconnect");
  
    while (1)
    {
        if (isDefined(self.pers["hardPointItem"]))
        {
            if (self.pers["hardPointItem"] == "helicopter_mp")
            {
                self.pers["hardPointItem"] = undefined;
            }
            else if (self maps\mp\gametypes\_hardpoints::triggerHardPoint(self.pers["hardPointItem"]))
            {
                self.pers["hardPointItem"] = undefined;
            }
        }
      
        wait 1;
    }
}

PeZBOTMainLoop()
{
	self endon( "disconnect" );

    self.bThreadsRunning = true;
  
    // Revival: respeta la pausa prematch antes de iniciar los hilos de IA.
    while(self.sessionstate != "playing" || (isDefined(level.inPrematchPeriod) && level.inPrematchPeriod) || (isDefined(level.gameEnded) && level.gameEnded))
    {
        self freezecontrols(true);
        wait 0.05;
    }

	self.bShooting = false;
	self.bSpamAnims = false;
	self.animWeapon = "ak47_mp_pezbot_stand_walk";
    self StopShooting();
    self.isBombCarrier = false;
    self.bombActionTimer = 0;
	self.dodgeTimer = gettime();
	self.vDodgeObjective = undefined;
	self setmovespeedscale(0);
	self.bThrowingGrenade = false;
	self.bMeleeAttacking = false;
	self.vObjectivePos = self.origin;
	self.currentGoal = "none";
	self.buggyBotCounter = 0;
	self.lastOrigin = self.origin;
	self.fTargetMemory = gettime()-15000;

    // Revival 0.0.26-test: short-term damage-source memory.
    self.revivalLastAttacker = undefined;
    self.revivalLastAttackerPos = undefined;
    self.revivalLastAttackerTime = 0;

    // Revival: guarda el spawn de esta vida y asigna rol de exploracion (0=guardia, 1=avance, 2=explorador).
    self.revivalSpawnOrigin = self.origin;
    self.revivalSpawnTime = gettime();
    self.revivalPushTargetWp = -1;
    self.revivalPushTargetUntil = 0;

    // Revival: memoria intermitente del frente humano para orientar la exploracion.
    self.revivalHumanGuideWp = -1;
    self.revivalHumanGuidePos = undefined;
    self.revivalHumanGuideUntil = 0;
    self.revivalHumanGuideNextCheck = gettime() + randomIntRange(1200, 3000);
    self.revivalHumanGuideStrength = 0.0;

    // 013p: estado de IA mejorada
    self PezAI_InitBotState();

    roleRoll = randomInt(100);
    if(roleRoll < 25)
        self.revivalPushRole = 0;
    else if(roleRoll < 82)
        self.revivalPushRole = 1;
    else
        self.revivalPushRole = 2;
	self.bPlantingBomb = false;
	self.hasChopperTarget = false;
	
	self.vMoveDirection = (0,1,0);
	self.fMoveSpeed = 0.0;
	self.bFaceNearestEnemy = true;
	self.currentStaticWp = -1;
    self.previousStaticWp = -1;
    self.bClampToGround = true;
	self.flankSide = (randomIntRange(0,2) - 0.5) * 2.0;
	self.iShouldCrouch = randomIntRange(0,2);
	
  	self.state = "combat";
	self.stance = "stand";
  	self SetAnim(self.weaponPrefix, self.stance, "walk");
  	self thread AnimSpam();
	
    self thread TargetBestEnemy();
    self thread ClampToGround();
    //self thread ProcessCommands();
    self thread HardpointUpdate();
  
	for(;;)
	{
        // Mantiene la IA pausada durante cualquier compuerta prematch o inicio de ronda.
	    while(self.sessionstate != "playing" || (isDefined(level.inPrematchPeriod) && level.inPrematchPeriod) || (isDefined(level.gameEnded) && level.gameEnded))
	    {
            self notify("BotMovementComplete");
            self notify("StopShooting");
            self notify("BotClimbComplete");
            if(isDefined(self.attachmentMover))
            {
                self unlink();
                self.attachmentMover delete();
                self.attachmentMover = undefined;
            }
            self BotGoal_ClearGoals();
            self.bShooting = false;
            self.bThrowingGrenade = false;
            self.bMeleeAttacking = false;
            self.bSpamAnims = false;
            self.state = "combat";
            self.stance = "stand";
            self.bClampToGround = true;
            self.fMoveSpeed = 0.0;
            self.fBaseMoveSpeed = 0.0;
            self.vMoveTarget = undefined;
            self.vRevivalMoveDirection = undefined;
            self.vRevivalMoveTarget = undefined;
            self.pezWasDown = true;
            self freezecontrols(true);
	        wait 0.05;
	    }
	
		// 013p: el hilo principal sobrevive a la muerte: al reaparecer se renueva el estado de IA
        if(isDefined(self.pezWasDown) && self.pezWasDown)
        {
            self.pezWasDown = false;
            self PezAI_OnRespawn();
        }

        // 013p: retirada para curarse (solo con la IA mejorada)
        if(isDefined(level.pezSmart) && level.pezSmart)
        {
            self PezAI_UpdateRetreat(gettime());

            if(self.pezRetreating)
            {
                self PezAI_RetreatTick();
                wait 0.05;
                continue;
            }
        }

        switch(self.state)
		{
			case "idle":
			    self.stance = "stand";
                self.bClampToGround = true;
				self.state = "idle";
			    break;
			  
			case "combat":
                if(isDefined(self.bestTarget))
                {
                    // Revival: evalua visibilidad del objetivo una sola vez por pase de combate.
                    targetVisibleThisPass = self CanSeeTarget();

                    if(targetVisibleThisPass)
                    {
                        self.bFaceNearestEnemy = true;
            
                        // 013p: crouch tactico breve en 1v1 (skill alto) para dificultar headshots; de pie si esta en retirada/emboscada
                        nowCombat = gettime();
                        if(isDefined(level.pezSmart) && level.pezSmart && (!isDefined(self.pezAmbushReactUntil) || nowCombat >= self.pezAmbushReactUntil))
                        {
                            distCrouch = distance(self.origin, self.bestTarget.origin);
                            if(level.pezSkill >= 0.6 && self.state != "climb" && !self.bThrowingGrenade && !self.bPlantingBomb && distCrouch > 140 && distCrouch < 950)
                            {
                                if(isDefined(self.pezCombatCrouchUntil) && nowCombat < self.pezCombatCrouchUntil)
                                {
                                    self.stance = "crouch";
                                }
                                else if(!isDefined(self.pezCombatCrouchCooldown) || nowCombat >= self.pezCombatCrouchCooldown)
                                {
                                    if(randomInt(100) < 28)
                                    {
                                        self.pezCombatCrouchUntil = nowCombat + randomIntRange(400, 750);
                                        self.pezCombatCrouchCooldown = self.pezCombatCrouchUntil + randomIntRange(1800, 3200);
                                        self.stance = "crouch";
                                    }
                                    else
                                    {
                                        self.pezCombatCrouchCooldown = nowCombat + 600;
                                    }
                                }
                                else if(self.stance == "crouch")
                                {
                                    self.stance = "stand";
                                }
                            }
                            else if(self.stance == "crouch")
                            {
                                self.stance = "stand";
                            }
                        }

                        //only shoot if facing target
                        if(self IsFacingAtTarget(self.bestTarget))
                        {
							dist = distance(self.origin, self.bestTarget.origin);
							if(dist < 75 && !self.bShooting && self PezAI_CanFireNow() && !self PezAI_IsSpawnProtected() && !self.bestTarget PezAI_IsSpawnProtected())
							{
								self thread StabKnife(dist, self.bestTarget);
                                if(self.bShooting)
                                    self PezAI_WaitStopShooting();						
                            }
                            else
                            // 013p: tiempo de reaccion humano antes de disparar o lanzar utilidad
                            if(self PezAI_CanFireNow() && !self.bestTarget PezAI_IsSpawnProtected())
                            {
                                // Revival 0.0.27-test: contextual tactical utility.
                                if(!self PezAI_IsSpawnProtected() && self ShouldUseTacticalUtility(dist))
                                {
                                    self thread ThrowGrenade(dist);
                                    if(self.bThrowingGrenade)
                                        self PezAI_WaitStopShooting();                                
                                }
                                else
                                {
                                    self thread ShootWeapon();
                                }
                            }
                            else
                            {
                                self StopShooting();
                            }
                        }
  
                        dodgeInterval = randomintrange(420, 720);
                        if(isDefined(level.pezSkill) && level.pezSkill >= 0.6)
                            dodgeInterval = randomintrange(320, 560);
                        canStrafeAgain = (!isDefined(self.pezStrafeUntil) || gettime() >= self.pezStrafeUntil);
                        if((self.currentGoal == "none" && canStrafeAgain) || (gettime()-self.dodgeTimer) > dodgeInterval || isdefined(self.vDodgeObjective))
                        {
//                          Print3d(self.origin + (0,0,70), "dodging", (1,0,0), 4);
                            self.dodgeTimer = gettime();
                            combatDist = distance(self.origin, self.bestTarget.origin);

                            // 013p: strafe lateral real en 1v1 cercano (sin depender de waypoints lejanos)
                            if(isDefined(level.pezSmart) && level.pezSmart && level.pezSkill >= 0.5 && combatDist < 950 && self.state != "climb")
                            {
                                if(!isDefined(self.pezStrafeDir))
                                {
                                    if(randomInt(2) == 0) self.pezStrafeDir = 1.0;
                                    else self.pezStrafeDir = -1.0;
                                }
                                else if(randomInt(100) < 45)
                                {
                                    self.pezStrafeDir = self.pezStrafeDir * -1.0;
                                }

                                toEnemy = (self.bestTarget.origin[0] - self.origin[0], self.bestTarget.origin[1] - self.origin[1], 0);
                                if(DistanceSquared((0,0,0), toEnemy) > 1.0)
                                {
                                    fwd2D = VectorNormalize(toEnemy);
                                    lat2D = (fwd2D[1] * self.pezStrafeDir, (0.0 - fwd2D[0]) * self.pezStrafeDir, 0);
                                    strafeDist = 105.0;
                                    strafeTarget = self.origin + (lat2D * strafeDist);
                                    trStrafe = bulletTrace(self.origin + (0,0,32), strafeTarget + (0,0,32), false, self);
                                    if(trStrafe["fraction"] < 0.75)
                                    {
                                        self.pezStrafeDir = self.pezStrafeDir * -1.0;
                                        lat2D = lat2D * -1.0;
                                        strafeDist = 115.0;
                                        strafeTarget = self.origin + (lat2D * strafeDist);
                                        trStrafe = bulletTrace(self.origin + (0,0,32), strafeTarget + (0,0,32), false, self);
                                    }

                                    if(trStrafe["fraction"] >= 0.55)
                                    {
                                        safeDist = strafeDist;
                                        if(trStrafe["fraction"] < 1.0)
                                            safeDist = (strafeDist * trStrafe["fraction"]) - 16.0;
                                        if(safeDist > 20.0)
                                        {
                                            strafeTarget = self.origin + (lat2D * safeDist);
                                            self.vDodgeObjective = undefined;
                                            self.vObjectivePos = strafeTarget;
                                            self BotGoal_ClearGoals();
                                            self.pezStrafeUntil = gettime() + 300;
                                            self BotMove(strafeTarget, 7.6);
                                        }
                                    }
                                    else if(isDefined(level.waypoints) && level.waypointCount > 0)
                                    {
                                        nearestWP = GetNearestStaticWaypoint(self.origin);
                                        dodgeChild = self SelectSafeDodgeChild(nearestWP);
                                        if(dodgeChild != -1)
                                            self.vObjectivePos = level.waypoints[dodgeChild].origin;
                                        self PathToObjective();
                                    }
                                }
                            }
                            else if(isDefined(level.waypoints) && level.waypointCount > 0)
                            {
                                nearestWP = GetNearestStaticWaypoint(self.origin);

                                if(isDefined(self.vDodgeObjective))
                                {
                                    wpPos = level.waypoints[nearestWP].origin;
                                    wpPos = (wpPos[0], wpPos[1], self.origin[2]);
                                    //close enough to nearest waypoint
                                    if(distance(self.origin, wpPos) <= (self.fMoveSpeed+5.0))
                                    {
                                        self.vObjectivePos = self.vDodgeObjective;
                                        self.vDodgeObjective = undefined;
                                    }
                                    else //go to nearest wp first
                                    {
                                        self.vObjectivePos = level.waypoints[nearestWP].origin;
                                    }
                                }
                                else
                                {
                                    //Waypoint-safe dodge: choose ONLY from explicitly linked children.
                                    //Prefer less crowded and more lateral links, but never invent/bypass a link.
                                    self.vObjectivePos = level.waypoints[nearestWP].origin;
                                    dodgeChild = self SelectSafeDodgeChild(nearestWP);
                                    if(dodgeChild != -1)
                                    {
                                        self.vDodgeObjective = level.waypoints[dodgeChild].origin;
                                    }
                                    else
                                    {
                                        self.vDodgeObjective = undefined;
                                    }
                                    self BotGoal_ClearGoals();
                                }
                  
                                self PathToObjective();
                            }
                            else
                            {
                                dodgeRange = 100.0;
                                self.vObjectivePos = self.origin + (randomfloatrange(dodgeRange * -1.0, dodgeRange), randomfloatrange(dodgeRange * -1.0, dodgeRange), 0);
                                self BotGoal_EnterGoal("DynWaypointFollowGoal");
                            }
                        }
                    }
					else
					if(isdefined(level.chopper) && !targetVisibleThisPass && self.hasChopperTarget)
					{
					    self.bFaceNearestEnemy = true;
            
                        //only shoot if facing target
                        if(self IsFacingAtTarget(level.chopper))
                        {
                            dist = distance(self.origin, level.chopper.origin);
							//bang bang
                            if(randomint(15) >= 1 || self PezAI_IsSpawnProtected()) // decrease rnd value to increase chance of rpg strike
                            {
                                self thread ShootWeapon();
                            }
                            // Granada (rama helicóptero, aunque ahora esté desactivado)
                            else //NADE!!
                            {
                                self StopShooting();
                                self thread ThrowGrenade(dist);
                                if(self.bThrowingGrenade)
                                    self PezAI_WaitStopShooting();
                            }
                        }
					} 
                    else //try see target, etc
                    {
                        self StopShooting();
                        self TryPlayGame();
                    }
                }
                else
                {
                    self StopShooting();
                    self TryPlayGame();
                }
			    break;
			
			case "dom":
			
			    //if we can see our target, go into combat
			    if(self CanSeeTarget())
			    {
                    self.bFaceNearestEnemy = true;
			        self.state = "combat";
                    self BotGoal_ClearGoals();
			    }
			    else //otherwise play domination
			    {
		            // 013p: reparto de bots entre banderas (ver PezAI_PickDomFlag)
		            closestFlag = self PezAI_PickDomFlag();
  		    
		            //found closest flag not on our team, so go capture it
		            if(closestFlag != -1)
		            {
                        self SetObjectivePos(level.flags[closestFlag].origin);
            
//                      println("closest flag at " + level.flags[closestFlag].origin);

                        if(distance(self.vObjectivePos, self.origin) <= (self.fMoveSpeed+5.0))
                        {
                            self.buggyBotCounter = 0;
                        }
  
                        self PathToObjective();
		            }
		            else //hunt and kill enemies
		            {
		                if(isDefined(self.bestTarget))
		                {
                            //use position of nearest waypoint to enemy so not as to go wandering off
                            //zombie mods probably want to just set the objective pos as self.bestTarget.origin so they can get into melee range
                            self PezAI_HuntBestTarget();
		                }
		                else
		                {
                            self TryForwardPressure();
		                }
		            }
 		            self TryPlayGame();
		        }
			    break;
			
			case "climb":
				    self.movementtype = "climb";
                    self.bFaceNearestEnemy = false;
                    self.bClampToGround = false;
                break;

			case "sd":
			
			    if(level.gametype != "sd") self.state = "combat";
				//if we can see our target and not trying to plant or defuse, go into combat
			    if(self CanSeeTarget() && self.bombActionTimer == 0)
			    {
                    self.bFaceNearestEnemy = true;
			        self.state = "combat";
                    self BotGoal_ClearGoals();
			    }
			    else //otherwise play search and destroy
			    {
			        if(isdefined(level.bombZones) && isdefined(level.sdBomb))
			        {
			            //if i am an attacker
			            if(self.pers["team"] == game["attackers"])
			            {
			                //if bomb is planted, attack nearest enemy
			                if(level.bombPlanted == true)
			                {
 		                        self.bFaceNearestEnemy = true;
								self.bPlantingBomb = false;
								if(isDefined(self.bestTarget))
		                        {
                                    //use position of nearest waypoint to enemy so not as to go wandering off
                                    //zombie mods probably want to just set the objective pos as self.bestTarget.origin so they can get into melee range
                                    self PezAI_HuntBestTarget();
		                        }
			                }
			                else //if i have the bomb, go to nearest bombsite and plant
			                if(isdefined(self.isBombCarrier) && self.isBombCarrier == true)
			                {
			                    //find closest bombzone
			                    nearestDistance = 9999999999;
			                    nearestBombZone = undefined;
			          
			                    for(b = 0; b < level.bombZones.size; b++)
			                    {
			                        distance = distance(level.bombZones[b].trigger.origin, self.origin);
			                        if(distance < nearestDistance)
			                        {
			                            nearestBombZone = level.bombZones[b];
			                            nearestDistance = distance;
			                        }
			                    }
			          
			                    if(isDefined(nearestBombZone))
			                    {
			                        //close enough so plant
			                        if(nearestDistance <= 60)
			                        {
			                            //planting
			                            if(self.bombActionTimer != 0)
			                            {
											self.bFaceNearestEnemy = false;
											self.bPlantingBomb = true;
											self.buggyBotCounter = 0;
			                                //planted
			                                if((gettime()-self.bombActionTimer) > level.plantTime*1000)
			                                {
												nearestBombZone maps\mp\gametypes\sd::onUsePlantObject(self);
			                                    nearestBombZone maps\mp\gametypes\sd::onEndUse(self.pers["team"], self, true);
			                                    self.bombActionTimer = 0;
                                                self detach("prop_suitcase_bomb", "TAG_WEAPON_LEFT");
			                                }
			                            }
			                            else //not planting yet start planting
			                            {
											self.bombActionTimer = gettime();
			                                nearestBombZone maps\mp\gametypes\sd::onBeginUse(self);
					                        self.bFaceNearestEnemy = false;
			                            }
			                        }
			                        else //too far away, go to bombsite
			                        {
										self SetObjectivePos(nearestBombZone.trigger.origin);
			                            self PathToObjective();
			                        }
			                    }
			                }
			                else //find bomb
			                {
			                    //check if any of my team members has the bomb
			                    protectTarget = undefined;
			                    for(f = 0; f < level.players.size; f++)
			                    {
			                        if(!self IsEnemy(level.players[f]) && isdefined(level.players[f].isBombCarrier) && level.players[f].isBombCarrier == true)
			                        {
			                            protectTarget = level.players[f];
			                            break;
			                        }
			                    }
			          
			                    // if one of my team members has the bomb, protect them
			                    if(isDefined(protectTarget) && isdefined(self.bestTarget))
			                    {
                                    //use position of nearest waypoint to enemy so not as to go wandering off
                                    //zombie mods probably want to just set the objective pos as self.bestTarget.origin so they can get into melee range
                                    self PezAI_SetHuntObjective();
			                    }
			                    else //none of my team has the bomb, find the bomb
			                    {
			                        self SetObjectivePos(level.sdBomb.trigger.origin);
			                    }
			          
			                    //go to where we need to go
                                self PathToObjective();
			                }
			            }
			            else //defender
			            {
			                if(level.bombPlanted == true)
			                {
			                    self SetObjectivePos(level.defuseObject.trigger.origin);
			                    
								//close enough defuse
			                    if(distance(self.vObjectivePos, self.origin) < 60)
			                    {
									//defusing
			                        if(self.bombActionTimer != 0)
			                        {
										self.buggyBotCounter = 0;
			                            //planted
			                            if((gettime()-self.bombActionTimer) > level.defuseTime*1000)
			                            {
											level.defuseObject maps\mp\gametypes\sd::onUseDefuseObject(self);
			                                level.defuseObject maps\mp\gametypes\sd::onEndUse(self.pers["team"], self, true);
			                                self.bombActionTimer = 0;
			                            }
			                        }
			                        else //not defusing yet, defuse
			                        {
										self.bombActionTimer = gettime();
			                            level.defuseObject maps\mp\gametypes\sd::onBeginUse(self);
			                        }
			                    }
			                    else //go to bomb
			                    {
                                    self PathToObjective();
                                }
			                }
			                else
			                //just find our enemies
		                    if(isDefined(self.bestTarget))
		                    {
                                //use position of nearest waypoint to enemy so not as to go wandering off
                                //zombie mods probably want to just set the objective pos as self.bestTarget.origin so they can get into melee range
                                self PezAI_HuntBestTarget();
		                    }
		                    else
		                    {
                                self TryForwardPressure();
		                    }
			            }
			        }
 		            self TryPlayGame();
			    }
			    break;

			case "koth":
			
			  //if we can see our target, go into combat
			  if(self CanSeeTarget())
			  {
          self.bFaceNearestEnemy = true;
			    self.state = "combat";
          self BotGoal_ClearGoals();
			  }
			  else //otherwise play headquarters
			  {
			    //if we dont own the radio, cap it
			    if(isDefined(level.radioObject) && level.radioObject maps\mp\gametypes\_gameobjects::getOwnerTeam() != self.pers["team"])
			    {
	          distance = Distance(self.origin, level.radioObject.trigger.origin);

            if(distance > 100.0)
            {  		        
              self SetObjectivePos(level.radioObject.trigger.origin);
            }
            else
            {
              self.vObjectivePos = self.origin;
              self.buggyBotCounter = 0;
            }
            self PathToObjective();
		      }
		      else //attack enemies if we own the radio
		      {
 		        if(isDefined(self.bestTarget))
		        {
              //use position of nearest waypoint to enemy so not as to go wandering off
              //zombie mods probably want to just set the objective pos as self.bestTarget.origin so they can get into melee range
              self PezAI_HuntBestTarget();
		        }
		        else
		        {
              self TryForwardPressure();
		        }
		      }
		      
		      self TryPlayGame();
		    }
			
			  break;

			case "sab":
			
			    //if we can see our target and not trying to plant or defuse, go into combat
			    if(self CanSeeTarget() && self.bombActionTimer == 0)
			    {
                    self.bFaceNearestEnemy = true;
			        self.state = "combat";
                    self BotGoal_ClearGoals();
			    }
			    else //play sabotage
			    {
			        otherTeam = "axis";
			    
			        if(self.pers["team"] == "axis")
			        {
			            otherTeam = "allies";
			        }
			    
			        //we either own the bomb or have planted the bomb
			        if(self.pers["team"] == level.sabBomb maps\mp\gametypes\_gameobjects::getOwnerTeam())
			        {
			            //if bomb is planted, attack nearest enemy
			            if(level.bombPlanted == true)
			            {
 		                    if(isDefined(self.bestTarget))
		                    {
                                //use position of nearest waypoint to enemy so not as to go wandering off
                                //zombie mods probably want to just set the objective pos as self.bestTarget.origin so they can get into melee range
                                self PezAI_HuntBestTarget();
		                    }
			            }
			            else //if i have the bomb, go to nearest bombsite and plant
			            if(isdefined(self.isBombCarrier) && self.isBombCarrier == true)
			            {
			                //get bombzone
			                nearestBombZone = level.bombZones[otherTeam];
			        
			                if(isDefined(nearestBombZone))
			                {
			                    //close enough so plant
  			                    if(distance(nearestBombZone.trigger.origin, self.origin) < 50)
			                    {
//			                        print3d(self.origin + (0,0,80), "In Range", (1,0,0), 2);
			                        //planting
			                        if(self.bombActionTimer != 0)
			                        {
										self.buggyBotCounter = 0;
			                            //planted
			                            if((gettime()-self.bombActionTimer) > level.plantTime*1000)
			                            {
			                                nearestBombZone maps\mp\gametypes\sab::onUse(self);
			                                nearestBombZone maps\mp\gametypes\sab::onEndUse(self.pers["team"], self, true);
			                                self.bombActionTimer = 0;
											//self detach("prop_suitcase_bomb", "TAG_WEAPON_LEFT");
			                            }
			                        }
			                        else //not planting yet start planting
			                        {
			                            //self attach("prop_suitcase_bomb", "TAG_WEAPON_LEFT");
										self.bombActionTimer = gettime();
			                            nearestBombZone maps\mp\gametypes\sab::onBeginUse(self);
										//self.bFaceNearestEnemy = false;
			                        }
			                    }
			                    else //too far away, go to bombsite
			                    {
//  	                            print3d(self.origin + (0,0,110), "GOING TO BOMBSITE", (1,0,0), 2);
			                        self SetObjectivePos(nearestBombZone.trigger.origin);
			                        self PathToObjective();
			                    }
			                }
			            }
			            else //check if any of my team members has the bomb
			            {
			                protectTarget = undefined;
			                for(f = 0; f < level.players.size; f++)
			                {
			                    if(!self IsEnemy(level.players[f]) && isdefined(level.players[f].isBombCarrier) && level.players[f].isBombCarrier == true)
			                    {
			                        protectTarget = level.players[f];
			                        break;
			                    }
			                }
			        
			                // if one of my team members has the bomb, shoot bad guys
			                //fixme, should make target, target nearest protect target
			                if(isDefined(protectTarget))
			                {
                                //use position of nearest waypoint to enemy so not as to go wandering off
                                //zombie mods probably want to just set the objective pos as self.bestTarget.origin so they can get into melee range
                                self PezAI_SetHuntObjective();
			                }
			        
			                //go to where we need to go
                            self PathToObjective();
			            }
			        }
			        else //other team owns the bomb
			        if(otherTeam == level.sabBomb maps\mp\gametypes\_gameobjects::getOwnerTeam())
			        {
			            if(level.bombPlanted == true)
			            {
			                //get bombzone
  		                    nearestBombZone = level.bombZones[self.pers["team"]];

			                self SetObjectivePos(nearestBombZone.trigger.origin);
			        
			                //close enough defuse
			                if(distance(self.vObjectivePos, self.origin) < 50)
			                {
			                    //defusing
			                    if(self.bombActionTimer != 0)
			                    {
			                        //self.bFaceNearestEnemy = false;
									//self thread PlantBomb();
									self.buggyBotCounter = 0;
			                        //planted
			                        if((gettime()-self.bombActionTimer) > level.defuseTime*1000)
			                        {
			                            nearestBombZone maps\mp\gametypes\sab::onUse(self);
			                            nearestBombZone maps\mp\gametypes\sab::onEndUse(self.pers["team"], self, true);
			                            self.bombActionTimer = 0;
										//self detach("prop_suitcase_bomb", "TAG_WEAPON_LEFT");
			                        }
			                    }
			                    else //not defusing yet, defuse
			                    {
			                        //level.bDefusingBomb = true;
									//self attach("prop_suitcase_bomb", "TAG_WEAPON_LEFT");
									self.bombActionTimer = gettime();
			                        nearestBombZone maps\mp\gametypes\sab::onBeginUse(self);
			                    }
			                }
			                else //go to planted bomb
			                {
                                self PathToObjective();
                            }
                        }
                        else //bomb not planted, attack enemies so they die before they can plant
                        { 
 		                    if(isDefined(self.bestTarget))
		                    {
                                //use position of nearest waypoint to enemy so not as to go wandering off
                                //zombie mods probably want to just set the objective pos as self.bestTarget.origin so they can get into melee range
                                self PezAI_HuntBestTarget();
                            }
                            else
                            {
                                self TryForwardPressure();
                            }
                        }
			        }
			        else //nobody has the bomb, go get it
			        {
		                self SetObjectivePos(level.sabBomb.trigger.origin);
                        self PathToObjective();
			        }
   		            self TryPlayGame();
  			    }
			    break;
			  
			case "followTheLeader":

        if(isDefined(self.leader))
        {
          //stop moving if too close
          if(DistanceSquared(self.origin, self.leader.origin) <= (200*200))
          {
            self BotGoal_ClearGoals();
          }
          
          //clear command if it's a follow the leader command
          if(self.leader.commandIssued == "1")
          {
            self.leader.commandIssued = "-1";
            println(self.name + " clearing follow command");
          }
        }
        
        //if we can see bad guys shoot em
			  if(self CanSeeTarget())
			  {
          self.bFaceNearestEnemy = true;
			    self.state = "combat";
          self BotGoal_ClearGoals();
			  }
			  else
			  {
    			self TryPlayGame();
			  }
			
			  break;
			  
			case "suppressingFire":
        if(isDefined(self.leader))
        {
        
          //stop moving if too close
          if(DistanceSquared(self.origin, self.leader.origin) <= (300*300))
          {
            self BotGoal_ClearGoals();
          }
          
          //clear command if it's a suppressingfire command
          if(self.leader.commandIssued == "4")
          {
            self.leader.commandIssued = "-1";
            println(self.name + " clearing suppress command");
          }
        }
        //if we can see bad guys shoot em
			  if(self CanSeeTarget())
			  {
          self.bFaceNearestEnemy = true;
			    self.state = "combat";
          self BotGoal_ClearGoals();
			  }
			  else //face suppress target and shoot
			  {
          self.bFaceNearestEnemy = false;
          
  			  targetDirection = VectorNormalize(self.suppressTarget - self.origin);
  			
			    //turn to face target
          self SetBotAngles(vectorToAngles(VectorNormalize(VectorSmooth(anglesToForward(self getplayerangles()), targetDirection, 0.16))));
          
          self thread ShootWeapon();

          direction = VectorNormalize((randomfloatrange(-1.0, 1.0), randomfloatrange(-1.0, 1.0), 0));
          safeMoveToPos = self FindSafeMoveToPos(direction, randomfloatrange(45.0, 110.0));
          moveSpeed = self.botwalkspeed * 0.85;
          
          //move
          self BotMove(safeMoveToPos, moveSpeed);
          
          //dodging so wait a while
          wait randomfloatrange(0.3, 0.6);

    			self TryPlayGame();
			  }
        
		    break;
		    
	  };
	  
    if(CanDebugDraw())
    {
	    //debug
      print3d(self.origin + (0, 0, 75), "STATE: " + self.state, (1,0,0), 2);
      print3d(self.origin + (0, 0, 65), "GOAL: " + self.currentGoal, (1,0,0), 2);
      print3d(self.vObjectivePos, self.name + " ObjectivePos", (1,0,0), 2);
      print3d(self.origin + (0, 0, 85), "weapon: " + self GetCurrentWeapon(), (1,0,0), 2);
      print3d(self.origin + (0, 0, 95), "movespeed: " + self.fMoveSpeed, (1,0,0), 2);
      print3d(self.origin + (0, 0, 105), "currentStaticWP: " + self.currentStaticWp, (1,0,0), 2);
      
    }
    
	  // 013p: 0.05s = 1 frame de servidor (0.025s ya se redondeaba a 1 frame)
	  wait 0.05;
	}

}

CanMove(from, direction, distance)
{
  //ray cast against everything
  trace = bulletTrace(from, from + (direction * distance), true, self);

  //line to collision is red
//  line(from, trace["position"], (1,0,0));

//  print3d( self.origin + ( 0, 0, 65 ),"Fraction " + trace["fraction"], (1,0,0), 2);
 
  return (trace["fraction"] == 1.0);
}

ClampToGround()
{
	self endon( "disconnect" );

  lastClampOrigin = undefined;

  while(1)
  {
    // 013p: solo si el bot esta vivo y se ha movido desde la ultima vez
    // (antes: una traza y un SetOrigin cada 0.05s aunque estuviera parado o muerto)
    if(self.bClampToGround && self.sessionstate == "playing")
    {
      if(!isDefined(lastClampOrigin) || DistanceSquared(self.origin, lastClampOrigin) > 0.25)
      {
        trace = bulletTrace(self.origin + (0,0,50), self.origin + (0,0,-200), false, self);

        if(trace["fraction"] < 1 && !isdefined(trace["entity"]))
        {
          // Revival 0.0.2: preserve horizontal locomotion while clamping to ground.
          clampPos = trace["position"];
          self SetOrigin((self.origin[0], self.origin[1], clampPos[2]));
        }

        lastClampOrigin = self.origin;
      }
    }
    wait 0.05;
  }
}

// stops shooting by freezing controls
StopShooting()
{
  self notify("StopShooting");
  self freezecontrols(true);
  self.bShooting = false;
  self.bThrowingGrenade = false;
  self.pezCombatKeepWeaponUntil = 0;
}

PezAI_WaitStopShooting()
{
    self common_scripts\utility::waittill_any("StopShooting", "killed_player", "BotReset");
    self.bShooting = false;
    self.bThrowingGrenade = false;
    if(!isDefined(self.sessionstate) || self.sessionstate != "playing")
        self StopShooting();
}

// noob hax, this just lets the test client jiggle happen for a bit so it can shoot
// fix this later, its BAAD MMKAY
ShootWeapon()
{
	self endon("StopShooting");
	self endon("disconnect");
	self endon("killed_player");
	
    if(self.bShooting || self.bThrowingGrenade)
    {
        return;
    }

    if(isDefined(self.pezNextFireTime) && gettime() < self.pezNextFireTime)
    {
        return;
    }

    if(self.state == "climb" || self PezAI_IsSpawnProtected() || (isDefined(level.gameEnded) && level.gameEnded) || (isDefined(level.inPrematchPeriod) && level.inPrematchPeriod))
    {
        self.bShooting = false;
        return;
    }

    if(isDefined(self.bestTarget) && (!isDefined(self.hasChopperTarget) || !self.hasChopperTarget) && self.bestTarget PezAI_IsSpawnProtected())
    {
        self.bShooting = false;
        return;
    }

  self.pers["weapon"] = self.actualWeapon;

  // 013p: si el arma real ya esta en la mano solo se rellena el cargador
  if(self GetCurrentWeapon() != self.pers["weapon"])
  {
    self giveweapon(self.pers["weapon"]);
    self SetWeaponAmmoClip(self.pers["weapon"], 30);
    self SetWeaponAmmoStock(self.pers["weapon"], 0);
    self setspawnweapon(self.pers["weapon"]);
    self switchtoweapon(self.pers["weapon"]);
  }
  else
  {
    self SetWeaponAmmoClip(self.pers["weapon"], 30);
  }

  if(isDefined(self.pers["weapon"]))
  {
    skill = level.pezSkill;
    
    self freezecontrols(false);
    self.bShooting = true;

    // Rafagas mas sostenidas y pausas mas cortas
    burstTime = 0.24 + (skill * 0.28);
    if(isDefined(level.pezSmart) && level.pezSmart && isDefined(self.bestTarget))
    {
        tgtDistShoot = Distance(self.origin, self.bestTarget.origin);
        if(tgtDistShoot < 700)
            burstTime = 0.32 + (skill * 0.38);
        else if(tgtDistShoot < 1300)
            burstTime = 0.24 + (skill * 0.28);
        else
            burstTime = 0.18 + (skill * 0.22);
    }
    wait burstTime;

    self freezecontrols(true);
    self.bShooting = false;

    pauseMs = randomIntRange(110, 210) + int((1.0 - skill) * 190.0);
    self.pezNextFireTime = gettime() + pauseMs;
    // Conserva el arma real entre rafagas para evitar TakeAllWeapons() constante
    self.pezCombatKeepWeaponUntil = self.pezNextFireTime + 250;
  }
  
  self notify("StopShooting");
}

// noob hax, this just lets the test client jiggle happen for a bit so it can shoot
// fix this later, its BAAD MMKAY
ShouldUseTacticalUtility(dist)
{
    if(self.bShooting || self.bThrowingGrenade)
        return false;

    if(!isDefined(self.revivalNextUtilityTime))
        self.revivalNextUtilityTime = 0;

    if(gettime() < self.revivalNextUtilityTime)
        return false;

    if(dist < 180 || dist > 1400)
        return false;

    // 013p: no regalar el 1v1 lanzando granadas cuando el enemigo es visible o con poca vida
    if(isDefined(level.pezSmart) && level.pezSmart)
    {
        if(isDefined(self.health) && self.health < 65)
            return false;
        if(dist < 900 && isDefined(self.bestTarget) && self PezAI_PlayerVisible(self.bestTarget, gettime()))
            return false;
    }

    bias = 45;
    if(isDefined(self.revivalUtilityBias))
        bias = self.revivalUtilityBias;

    chance = 3;
    if(bias >= 40) chance++;
    if(bias >= 60) chance++;
    if(bias >= 75) chance++;

    if(randomInt(100) >= chance)
        return false;

    self.revivalNextUtilityTime = gettime() + randomIntRange(5500, 12000);
    return true;
}

// Revival: seleccion ponderada de utilidad tactica.
ThrowGrenade(dist)
{
	self endon("StopShooting");
	self endon("disconnect");
	self endon("killed_player");
	
    if(self.bShooting || self.bThrowingGrenade || self PezAI_IsSpawnProtected() || (isDefined(level.gameEnded) && level.gameEnded) || (isDefined(level.inPrematchPeriod) && level.inPrematchPeriod))
    {
        return;
    }
  
    self BotGoal_ClearGoals();
    roll = randomInt(100);

    if(dist < 400)
    {
        if(roll < 35) self SetAnim("flash_mp", "stand", "grenade");
        else if(roll < 65) self SetAnim("concussion_mp", "stand", "grenade");
        else if(roll < 90) self SetAnim("frag_mp", "stand", "grenade");
        else self SetAnim("smoke_mp", "stand", "grenade");
    }
    else if(dist < 850)
    {
        if(roll < 45) self SetAnim("frag_mp", "stand", "grenade");
        else if(roll < 70) self SetAnim("flash_mp", "stand", "grenade");
        else if(roll < 85) self SetAnim("concussion_mp", "stand", "grenade");
        else self SetAnim("smoke_mp", "stand", "grenade");
    }
    else
    {
        if(roll < 45) self SetAnim("smoke_mp", "stand", "grenade");
        else if(roll < 75) self SetAnim("frag_mp", "stand", "grenade");
        else if(roll < 90) self SetAnim("flash_mp", "stand", "grenade");
        else self SetAnim("concussion_mp", "stand", "grenade");
    }

    self.bThrowingGrenade = true;
    self freezecontrols(false);
    wait 0.75;
    self freezecontrols(true);
    self.bThrowingGrenade = false;

    self SetAnim(self.weaponPrefix, "stand", "walk");

    self notify("StopShooting");
}

StabKnife(dist, target)
{
	self endon("StopShooting");
	self endon("disconnect");
	self endon("killed_player");
	self endon("dead");
	
    if(self.bShooting || self.bThrowingGrenade)
    {
		return;
    }
  
    self BotGoal_ClearGoals();

	target.position = target.origin + common_scripts\utility::vectorScale(anglesToForward(target.angles),55);
	self giveweapon("knife_pezbot_mp");
	self SetWeaponAmmoClip("knife_pezbot_mp", 1);
	self setspawnweapon("knife_pezbot_mp");
	self switchtoweapon("knife_pezbot_mp");
	
	self.pers["weapon"] = "knife_pezbot_mp";
    self giveweapon(self.pers["weapon"]);
    self SetWeaponAmmoClip(self.pers["weapon"], 1);
    self SetWeaponAmmoStock(self.pers["weapon"], 0);
    self setspawnweapon(self.pers["weapon"]);
	self switchtoweapon(self.pers["weapon"]);

	self.bShooting = true;
	wait 0.2;
	self playsound("melee_knife_stab");
	wait 0.2;
	if(isDefined(target) && isDefined(target.sessionstate) && target.sessionstate == "playing" && DistanceSquared(self.origin, target.origin) < 13225)
        target thread [[level.callbackPlayerDamage]](self, self, 100, 0, "MOD_MELEE", self.actualWeapon, self.origin, self.origin, "none", 0);

    self freezecontrols(true);
	self.bShooting = false;
    self SetAnim(self.weaponPrefix, "stand", "walk");

    self notify("StopShooting");
}

// returns true if attacker attacked me
AttackedMe(attacker)
{
  if(isDefined(self.revivalLastAttacker) && self.revivalLastAttacker == attacker && isDefined(self.revivalLastAttackerTime) && (gettime() - self.revivalLastAttackerTime) < 4500)
  {
    return true;
  }

  if(!isDefined(self.attackers))
  {
    return false;
  }
  
  if(isDefined(self.murderer) && self.murderer == attacker)
  {
//    print3d(self.origin + (0,0,100), "Chasing MURDERER", (0,0,1), 4);
    return true;
  }
  
  for(i = 0; i < self.attackers.size; i++)
  {
    if(isDefined(self.attackers[i]) && self.attackers[i] == attacker)
    {
      return true;
    }
  }
  
  return false;
}

SetBotAngles(angles)
{
    self setplayerangles(angles);

}

// Apunta al enemigo visible mas cercano o al atacante actual.
TargetBestEnemy()
{
	self endon( "disconnect" );

    // 013p: desfase aleatorio para que los bots no hagan el trabajo pesado en el mismo frame
    wait (0.05 + randomFloatRange(0.0, 0.1));

    while(1)
    {
        if(isDefined(level.pezSmart) && level.pezSmart)
        {
            // IA mejorada: percepcion y apuntado (ver PezAI_TargetTick)
            self PezAI_TargetTick();
            wait 0.05;
        }
        else
        {
            self PezAI_LegacyTargetTick();
            wait 0.1;
        }
    }
}

BotMove(_vMoveTarget, _fMoveSpeed)
{
  //cancel any previous moves
  self notify( "BotMovementComplete" );

  //regular cheap movement  
	self.vMoveTarget = _vMoveTarget;
	self.fMoveSpeed =  _fMoveSpeed;
	self.fBaseMoveSpeed = self.fMoveSpeed;
	dist = undefined;
	//calc move direction
	moveDirection = VectorNormalize(self.vMoveTarget - self.origin);
	if(isdefined(self.bestTarget) && isdefined(self.bestTarget.origin)) dist = distance(self.bestTarget.origin, self.origin);
	//get forward direction
  forward = anglesToForward(self getplayerangles());	

  //set new anim
  newMoveType = "idle";
  
  //get dot between forward and our move direction
  dot = vectordot(forward, moveDirection);

  if(1)  
  {
	//running
    if(_fMoveSpeed > 8.5 && self.stance != "crouch" && self.state != "climb")
    {
      if(isdefined(dist) && dist >= self.botRunDist)
	  {
	    newMoveType = "run";
		self.stance = "stand";
	  }
	  else
	  {
	    newMoveType = "walk";
	  }
    
	}
    //else //walking
    //{
    //  newMoveType = "walk";
    //}
	else
	if(self.state == "climb")
    {
        self.stance = "climb";
        newMoveType = "up";
        self.bClampToGround = false;
    }
	else
	if(self.state == "idle")
    {
        self.stance = "stand";
        newMoveType = "craim";
        self.bClampToGround = true;
    }
    else //walking
    {
      newMoveType = "walk";
    }
  }

  //climbing  
  if(self.state == "climb")
  {
    self.stance = "climb";
    newMoveType = "up";
    self.bClampToGround = false;
  }
  
// 013p: reproduce animacion de movimiento; en destino conserva la actual (MonitorMovement gestiona idle).
	if(self.state == "climb" || DistanceSquared(self.origin, self.vMoveTarget) > 4.0)
	    self SetAnim(self.weaponPrefix, self.stance, newMoveType);
	
	//start move thread
  self thread BotMoveThread();
  
  if(self.state != "climb")
  {
    //start movement monitor thread
    self thread MonitorMovement();
  }

}

// push self out of other players
PushOutOfPlayers()
{
  //Commented out as of 006p to prevent bots getting stuck
  //zombie mods probably want to re-enable this

/*
  //push out of other players
  players = level.players;
  for(i = 0; i < players.size; i++)
  {
    player = players[i];
    
    if(player == self)
      continue;
      
    distance = distance(player.origin, self.origin);
    minDistance = 30;
    if(distance < minDistance) //push out
    {
      
      pushOutDir = VectorNormalize((self.origin[0], self.origin[1], 0)-(player.origin[0], player.origin[1], 0));
      trace = bulletTrace(self.origin + (0,0,20), (self.origin + (0,0,20)) + (pushOutDir * ((minDistance-distance)+10)), false, self);

      //debug
      if(CanDebugDraw())
      {
        print3d(self.origin + (0, 0, 85), "PUSHOUT " + distance, (1,0,0), 2);
        line(self.origin + (0,0,20), (self.origin + (0,0,20)) + (pushOutDir * ((minDistance-distance)+10)), (1,0,0));
      }
      
      //no collision, so push out
      if(trace["fraction"] == 1)
      {
        pushoutPos = self.origin + (pushOutDir * (minDistance-distance));
        self SetOrigin((pushoutPos[0], pushoutPos[1], self.origin[2])); 
//        self.attachmentMover.origin = (pushoutPos[0], pushoutPos[1], self.origin[2]);
      }
    }
  }
*/
}

// Monitors the movement speed and anim based on direction
MonitorMovement()
{
	self endon("BotMovementComplete");
	self endon("disconnect");
	self endon("killed_player");
    self endon("BotReset");

    // 0.0.37-test: rastrea desplazamiento horizontal real separado del estado de movimiento.
    previousAnimOrigin = self.origin;

    while(1)
    {
        if(!isDefined(self.sessionstate) || self.sessionstate != "playing")
        {
            self SetAnim(self.weaponPrefix, self.stance, "craim");
            return;
        }

	    // 013p: se eliminan moveDirection/forward/dot (no se usaban)
	    dist = undefined;
        if(isdefined(self.bestTarget) && isdefined(self.bestTarget.origin)) dist = distance(self.bestTarget.origin, self.origin);
    
        self.fMoveSpeed = self.fBaseMoveSpeed;
        newMoveType = "walk";

		if(1)    
		{
			if(self.bPlantingBomb)
			{
				self.stance = "stand";
				newMoveType = "plant";
				//wait 0.05;
			}
			else
			if(self.stance == "climb")
			{
			
			}
			
            //running / walking
			else
			{
				forceSprint = ((isDefined(self.pezRetreating) && self.pezRetreating) || (isDefined(self.pezAmbushReactUntil) && gettime() < self.pezAmbushReactUntil)) && !self.bShooting && self.stance != "crouch";
				if(forceSprint || (self.fBaseMoveSpeed > 8.5 && self.stance != "crouch" && isdefined(dist) && dist >= self.botRunDist))
				{
				   newMoveType = "run";
				   self.fMoveSpeed = 12.5;
				}
				else
				{
				   newMoveType = "walk";
				   self.fMoveSpeed = self.botwalkspeed;
				}
			}
		}

    //shooting, keep moving actively like a human player
    if(self.bShooting)
    {
        if(isDefined(level.pezSkill) && level.pezSkill >= 0.6 && isDefined(dist) && dist < 900)
            self.fMoveSpeed = 7.6;
        else
            self.fMoveSpeed = self.botwalkspeed * 0.85;
    }
    else if(isDefined(self.pezStrafeUntil) && gettime() < self.pezStrafeUntil && self.stance != "crouch" && !(isDefined(self.pezRetreating) && self.pezRetreating) && !(isDefined(self.pezAmbushReactUntil) && gettime() < self.pezAmbushReactUntil))
    {
        self.fMoveSpeed = 7.6;
    }

    keepCombatWeapon = (isDefined(self.pezCombatKeepWeaponUntil) && gettime() < self.pezCombatKeepWeaponUntil && self.state != "climb" && self.stance != "climb" && !self.bPlantingBomb);

    if(!self.bThrowingGrenade && !keepCombatWeapon)
    {
    // 0.0.37-test: reconcilia la animacion con el desplazamiento horizontal real.
        currentAnimOrigin = self.origin;
        actualMoveDistance = Distance((currentAnimOrigin[0], currentAnimOrigin[1], 0), (previousAnimOrigin[0], previousAnimOrigin[1], 0));

        if((newMoveType == "walk" || newMoveType == "run") && (actualMoveDistance <= 1.5 || !isDefined(self.fMoveSpeed) || self.fMoveSpeed <= 0))
        {
            newMoveType = "craim";
        }

        previousAnimOrigin = currentAnimOrigin;

        //play correct anim for movement
	    self SetAnim(self.weaponPrefix, self.stance, newMoveType);
	}
    else
    {
        // Keep the displacement sample current while grenade animation owns
        // presentation so returning to locomotion does not use a stale sample.
        previousAnimOrigin = self.origin;
    }

    wait 0.1;
  }

}

BotMoveThread()
{
	self endon("BotMovementComplete");
	self endon("disconnect");
	self endon("killed_player");
  self endon("BotReset");
  
  if(self.bPlantingBomb)
  {
     self notify( "BotMovementComplete" );
	 return;
  }
  
  while(1)
  {
    if(!isDefined(self.sessionstate) || self.sessionstate != "playing" || !isDefined(self.vMoveTarget) || !isDefined(self.fMoveSpeed) || self.fMoveSpeed <= 0 || self IsStunned()/* || level.gameEnded || level.inPrematchPeriod*/)
    {
      self notify( "BotMovementComplete" );
      return;
    }
	
    moveTarget = self.vMoveTarget;
    dist2D = Distance((moveTarget[0], moveTarget[1], 0), (self.origin[0], self.origin[1], 0));
    absZ = abs(moveTarget[2] - self.origin[2]);
    if(dist2D <= self.fMoveSpeed && absZ <= 64.0)
    {
      self SetOrigin((moveTarget[0], moveTarget[1], self.origin[2]));
      self PushOutOfPlayers();
      self notify( "BotMovementComplete" );
      return;
    }
    else
    {
    // Revival: giro suavizado descartando direcciones obsoletas tras pausas/cambios de ruta.
      targetMoveDirection = VectorNormalize(moveTarget-self.origin);
      moveDistance = Distance(self.origin, moveTarget);

    // Revival: separacion suave respecto a companeros cercanos (solo direccion).
      separationDirection = (0,0,0);
      separationCount = 0;

      // 013p: la separacion se recalcula cada 3 pasadas (0.15s) usando la lista compartida de
      // jugadores vivos y distancias al cuadrado (antes: todos los jugadores, cada 0.05s, con raiz)
      if(isDefined(self.pezSepTick) && self.pezSepTick > 0 && isDefined(self.pezSepDir))
      {
        self.pezSepTick--;
        separationDirection = self.pezSepDir;
        separationCount = self.pezSepCount;
      }
      else
      {
        self.pezSepTick = 2;

        if(isDefined(level.pezAlive))
        {
          for(i = 0; i < level.pezAlive.size; i++)
          {
            nearbyPlayer = level.pezAlive[i];

            if(!isDefined(nearbyPlayer) || nearbyPlayer == self)
              continue;

            if(!isdefined(nearbyPlayer.pers["team"]) || nearbyPlayer.pers["team"] != self.pers["team"])
              continue;

            nearbyDistSq = DistanceSquared(self.origin, nearbyPlayer.origin);

            if(nearbyDistSq < 1296 && nearbyDistSq > 0)
            {
              separationDirection += VectorNormalize(self.origin-nearbyPlayer.origin);
              separationCount++;
            }
          }
        }

        self.pezSepDir = separationDirection;
        self.pezSepCount = separationCount;
      }

      if(separationCount > 0 && moveDistance > (self.fMoveSpeed * 3))
      {
        separationDirection = VectorNormalize(separationDirection);
        targetMoveDirection = VectorNormalize((targetMoveDirection * 0.85) + (separationDirection * 0.15));
      }

      // Suaviza el cambio de direccion incluso al cambiar de objetivo (evita saltos bruscos en strafe)
      if(!isdefined(self.vRevivalMoveDirection))
        self.vRevivalMoveDirection = targetMoveDirection;

      // 013p fix: evita la singularidad de VectorNormalize(VectorSmooth(...)) en giros > 90° / 180°
      // (con fFactor < 0.5 el bot seguia caminando en sentido opuesto hacia atras).
      turnDot = VectorDot(self.vRevivalMoveDirection, targetMoveDirection);
      sharpTurn = (turnDot <= 0.0);

      if(sharpTurn || moveDistance < (self.fMoveSpeed * 3))
      {
        self.vRevivalMoveTarget = moveTarget;
        self.vRevivalMoveDirection = targetMoveDirection;
      }
      else if(!isdefined(self.vRevivalMoveTarget) || Distance(self.vRevivalMoveTarget, moveTarget) > 1)
      {
        self.vRevivalMoveTarget = moveTarget;
        self.vRevivalMoveDirection = VectorNormalize(VectorSmooth(self.vRevivalMoveDirection, targetMoveDirection, 0.25));
      }
      else
      {
        self.vRevivalMoveDirection = VectorNormalize(VectorSmooth(self.vRevivalMoveDirection, targetMoveDirection, 0.35));
      }

      // Reduce el paso temporalmente cuando el bot esta frenando/invirtiendo direccion
      dirDot = VectorDot(self.vRevivalMoveDirection, targetMoveDirection);
      stepSpeed = self.fMoveSpeed;
      if(sharpTurn || dirDot < 0.5)
        stepSpeed = self.fMoveSpeed * 0.55;

      proposedMove = self.origin + (self.vRevivalMoveDirection * stepSpeed);

      // Reject a smoothed step that would cross world geometry.
      // Fall back to the direct waypoint direction for this update.
      moveTrace = bulletTrace(self.origin + (0,0,20), proposedMove + (0,0,20), false, self);

      if(moveTrace["fraction"] < 1 && !isdefined(moveTrace["entity"]))
      {
        self.vRevivalMoveDirection = targetMoveDirection;
        proposedMove = self.origin + (targetMoveDirection * self.fMoveSpeed);
        fallbackTrace = bulletTrace(self.origin + (0,0,20), proposedMove + (0,0,20), false, self);
        if(fallbackTrace["fraction"] < 1 && !isdefined(fallbackTrace["entity"]))
        {
          self notify( "BotMovementComplete" );
          return;
        }
      }

//      self.attachmentMover.origin = proposedMove;
      self SetOrigin(proposedMove);
      self PushOutOfPlayers();
    }
    wait 0.05;
  }
}

// smooth between two vectors by factor 'fFactor' in the form (vC = (vA * (1-factor)) + (vB * factor));)
VectorSmooth(vA, vB, fFactor)
{
  fFactorRecip = 1.0-fFactor;
  
  vRVal = ((vA * fFactorRecip) + (vB * fFactor));
  
  return vRVal;
}

IsEnemyChopper()
{

  if(level.chopper.pers["team"] != self.pers["team"])
  {
    return (true);
  }
  
  return (false);
}

IsEnemy(player)
{
  // 013p: level.pezIsDM se calcula una vez en init() (antes: getdvar("g_gametype") en cada llamada)
  if(player != self && player.sessionteam != "spectator" && player.pers["team"] != "spectator" && (player.pers["team"] != self.pers["team"] || level.pezIsDM))
  {
    return (true);
  }
  
  return (false);
}

// finds a safe spot to move to in the direction specified
FindSafeMoveToPos(direction, distance)
{
	from = self.origin + (0,0,20);
	bCanMove = false;
	//try move in direction 
  if(CanMove(from, direction, distance))
  {
    bCanMove = true;
  }
  else // try strafe
  {
    //get right direction from cross product
    direction = VectorCross(direction, (0,0,1));
    
    //dont always strafe right
    direction = direction * ((RandomInt(2) - 0.5) * 2.0);
    
    //halve distance for tight areas
    distance = distance * 0.5;
    
    //try strafe 
    if(CanMove(from, direction, distance))
    {
      bCanMove = true;
    }
    else //try strafe opposite direction
    {
      direction = direction * -1.0;
      if(CanMove(from, direction, distance))
      {
        bCanMove = true;
      }
    }
  }

  safePos = self.origin;
  
  //woohoo, i can move
  if(bCanMove)
  {
    safePos = self.origin + (direction*distance);
  }
  
  return (safePos);
}

// Starts a bot goal thread
BotGoal_EnterGoal(goal)
{
  if(isdefined(self.currentGoal) && self.currentGoal == goal)
  {
    return;
  }

//  println("Entering Goal" + goal);

  //clear all active goals so they dont fight with eachother (can probably fix this)
  self BotGoal_ClearGoals();

  //make sure we know what goal we are in  
  self.currentGoal = goal;
  
  switch(goal)
  {
    case "MeleeCombatGoal":
      self thread BotGoal_MeleeCombatGoal();
      break;  
      
    case "DynWaypointFollowGoal":
      self thread BotGoal_DynWaypointFollowGoal();
      break;  
      
    case "StaticWaypointFollowGoal":
      self thread BotGoal_StaticWaypointFollowGoal();
      break;  
      
  };

}

// Ends all current goal threads
BotGoal_ClearGoals()
{
  self notify ( "MeleeCombatGoalComplete" );
  self notify ( "DynWaypointFollowGoalComplete" );
  self notify ( "StaticWaypointFollowGoalComplete" );
  self.currentStaticWp = -1;
  self.currentGoal = "none";
}

// Melee combat goal for bot (Stabs, keeps in range etc)
BotGoal_MeleeCombatGoal()
{
  self endon ( "MeleeCombatGoalComplete" );
	self endon( "disconnect" );
	self endon("killed_player");
  
  while(1)
  {
    //stay in range
    if(isDefined(self.bestTarget))
    {
      //FIXME: should do both of these in the one function
      targetRange = Distance(self.bestTarget.origin, self.origin);
      direction = VectorNormalize(self.bestTarget.origin - self.origin);

      safeMoveToPos = self.origin;
      moveSpeed = 12.0;
      
      //too far away get closer
      if(targetRange > 100)
      {
        safeMoveToPos = self FindSafeMoveToPos(direction, 50.0);
        //move
        self BotMove(safeMoveToPos, moveSpeed);
      }
      else //in range, stabbage
      {
           wait randomfloatrange(0.05, 0.10);
			self thread StabKnife();
			//self waittill("StopKnifing");
      }
      
    }
    wait 0.1;
  }
}

ClampWpToGround(wpPos)
{
  trace = bulletTrace(wpPos, wpPos + (0,0,-300), false, undefined);
  
  if(trace["fraction"] < 1)
  {
    return trace["position"] + (0,0,30);
  }
  else
  {
    //probably under the ground, trace up
    trace = bulletTrace(wpPos, wpPos + (0,0,20), false, undefined);
    if(trace["fraction"] < 1)
    {
      return trace["position"] + (0,0,30);
    }
    else
    {
      return wpPos;
    }
  }

}

// Clamp a in between min and max
Clamp(min, a, max)
{
  return max(min(a, max), min);
}

// Genera waypoints dinamicos bordeando obstaculos hacia el objetivo.
BuildDynWaypointList()
{
    self.dynWaypointCount = 0;
    self.currDynWaypoint = 0;

    from = self.origin + (0,0,30);
    targetFlat = (self.vObjectivePos[0], self.vObjectivePos[1], from[2]);
    if(DistanceSquared(targetFlat, from) < 1.0)
    {
        self.dynWaypointList = [];
        self.dynWaypointList[0] = ClampWpToGround(from);
        self.dynWaypointCount = 1;
        return true;
    }

    enemydirection = VectorNormalize(targetFlat - from);
    direction = enemydirection;
    distance = 30.0;
    self.dynWaypointList = [];
    bCanTurnToTarget = true;
    maxWaypointCount = randomintrange(40, 60);
    lastWallDirection = (1,0,0);
    bValidLastWallDirection = false;

    while(self.dynWaypointCount < maxWaypointCount)
    {
        self.dynWaypointList[self.dynWaypointCount] = ClampWpToGround(from);
        self.dynWaypointCount++;

        trace = bulletTrace(from, from + (direction * distance), false, self);

        targetFlat = (self.vObjectivePos[0], self.vObjectivePos[1], from[2]);
        enemydirection = VectorNormalize(targetFlat - from);

        if(trace["fraction"] == 1)
        {
            from = trace["position"];

            if(bCanTurnToTarget)
            {
                direction = enemydirection;
                bValidLastWallDirection = false;
            }
            else if(bValidLastWallDirection)
            {
                trace = bulletTrace(from, from + (lastWallDirection * distance * 2.0), false, self);
                if(trace["fraction"] == 1)
                {
                    direction = lastWallDirection;
                    from = trace["position"];
                    dot = vectorDot(enemydirection, direction);
                    if(dot > 0.5)
                        bCanTurnToTarget = true;
                    bValidLastWallDirection = false;
                }
            }
        }
        else
        {
            bCanTurnToTarget = false;
            colNormal = trace["normal"];
            colPos = trace["position"];
            from = colPos + (VectorNormalize(VectorSmooth(direction * -1.0, colNormal, 0.5)) * 20.0);

            tanDirection = VectorCross(direction * -1.0, (0,0,1));

            if(bValidLastWallDirection)
            {
                if(vectordot(lastWallDirection * -1.0, tanDirection) < 0)
                    tanDirection = tanDirection * -1.0;
            }
            else
            {
                if(vectordot(enemydirection, tanDirection) < 0)
                    tanDirection = tanDirection * -1.0;
            }

            lastWallDirection = colNormal * -1.0;
            bValidLastWallDirection = true;
            direction = tanDirection;
        }

        // fin en distancia 2D (no 3D con el offset Z=+30)
        if(Distance((self.vObjectivePos[0], self.vObjectivePos[1], 0), (from[0], from[1], 0)) <= (distance + 5.0))
        {
            if(self.dynWaypointCount < maxWaypointCount)
            {
                self.dynWaypointList[self.dynWaypointCount] = ClampWpToGround(from);
                self.dynWaypointCount++;
            }
            return true;
        }
    }

    return true;
}

// Dynamic waypoint follow goal, follows a dynamically generated list of waypoints
BotGoal_DynWaypointFollowGoal()
{
  self endon("DynWaypointFollowGoalComplete");
  self endon("disconnect");
  self endon("killed_player");

  self BuildDynWaypointList();

  if(!isDefined(self.dynWaypointCount) || self.dynWaypointCount <= 0)
  {
    self.currentGoal = "none";
    self notify("DynWaypointFollowGoalComplete");
    return;
  }

  lastIdx = -1;
  bestDist = 999999.0;
  noProgressTicks = 0;

  walkSpeed = self.botwalkspeed;
  if(!isDefined(walkSpeed) || walkSpeed <= 0)
    walkSpeed = 6.0;

  // Inicia el movimiento desde el primer waypoint para evitar quedarse parado tras spawn o BotReset
  if(self.currDynWaypoint >= 0 && self.currDynWaypoint < self.dynWaypointCount)
  {
    startWp = (self.dynWaypointList[self.currDynWaypoint][0], self.dynWaypointList[self.currDynWaypoint][1], self.origin[2]);
    self BotMove(startWp, walkSpeed);
  }

  while(1)
  {
    if(!isDefined(self.sessionstate) || self.sessionstate != "playing" || self.currDynWaypoint < 0 || self.currDynWaypoint >= self.dynWaypointCount)
    {
      self.currentGoal = "none";
      self notify("DynWaypointFollowGoalComplete");
      return;
    }

    tempWp = (self.dynWaypointList[self.currDynWaypoint][0], self.dynWaypointList[self.currDynWaypoint][1], self.origin[2]);

    closeThreat = (isDefined(self.bestTarget) && isDefined(self.bestTarget.sessionstate) && self.bestTarget.sessionstate == "playing" && (DistanceSquared(self.origin, self.bestTarget.origin) < 67600 || self AttackedMe(self.bestTarget)));
    if(self CanSeeTarget() || closeThreat)
    {
      self.bFaceNearestEnemy = true;
    }
    else
    {
      self.bFaceNearestEnemy = false;
      self SetBotAngles(vectorToAngles(VectorNormalize(VectorSmooth(anglesToForward(self getplayerangles()), VectorNormalize(tempWp - self.origin), 0.14))));
    }

    distToWp = Distance(tempWp, self.origin);

    if(lastIdx != self.currDynWaypoint)
    {
      lastIdx = self.currDynWaypoint;
      bestDist = distToWp;
      noProgressTicks = 0;
    }
    else if(distToWp < (bestDist - 2.0))
    {
      bestDist = distToWp;
      noProgressTicks = 0;
    }
    else
    {
      noProgressTicks++;
      if(noProgressTicks >= 16)
      {
        self.revivalPushTargetWp = -1;
        self.revivalPushTargetUntil = 0;
        self.currentGoal = "none";
        self notify("DynWaypointFollowGoalComplete");
        return;
      }
    }

    moveThresh = self.fMoveSpeed;
    if(!isDefined(moveThresh) || moveThresh <= 0)
      moveThresh = walkSpeed;

    if(distToWp <= (moveThresh + 5.0))
    {
      self.currDynWaypoint++;

      if(self.currDynWaypoint >= self.dynWaypointCount)
      {
        self.currentGoal = "none";
        self notify("DynWaypointFollowGoalComplete");
        return;
      }
      else
      {
        tempWp = (self.dynWaypointList[self.currDynWaypoint][0], self.dynWaypointList[self.currDynWaypoint][1], self.origin[2]);
        self BotMove(tempWp, walkSpeed);
      }
    }
    else if(!isDefined(self.fMoveSpeed) || self.fMoveSpeed <= 0 || !isDefined(self.vMoveTarget))
    {
      self BotMove(tempWp, walkSpeed);
    }

    if(level.botbattlechatter && self.pers["team"] == "axis")
    {
      self.throwg = randomInt(1000);
      if(self.throwg == 74)
      {
        self thread soundIdleChatter();
        self.throwg = [];
      }
    }

    self DrawDynWaypointList();
    wait 0.05;
  }
}

// debug draw dynamic waypoint list
DrawDynWaypointList()
{
  if(CanDebugDraw())
  {
    for(i = 0; i < self.dynWaypointCount-1; i++)
    {
      line(self.dynWaypointList[i], self.dynWaypointList[i] + (0,0,200), (1,1,0));
      line(self.dynWaypointList[i], self.dynWaypointList[i+1], (0,1,1));
    }

    line(self.dynWaypointList[self.dynWaypointCount-1], self.dynWaypointList[self.dynWaypointCount-1] + (0,0,200), (1,1,0));
  }
}

// Waypoints estaticos: arreglo con tipo (stand, crouch, prone, camp, climb, etc.), origen e hijos.

// converts a string into a float
atof(string)
{
  setdvar("temp_float", string);
  return getdvarfloat("temp_float");
}

// converts a string into an integer
atoi(string)
{
  setdvar("temp_int", string);
  return getdvarint("temp_int");
}

// Loads static waypoint list from file
LoadStaticWaypoints()
{
  filename = "PeZBOT_" + tolower(getdvar("mapname")) + "_WP.csv";
  
  compiledFilename = "waypoints/PeZBOT_WP_0.csv";
  level.waypointCount = 0;
  level.waypoints = [];
  
  iLineOffset = 0;
  string = TableLookup(compiledFilename, 0, 0, 1);
//  println("read '" + string + "'");
  iWPFileCount = int(string);
  
  for(i = 0; i < iWPFileCount; i++)
  {
    string = TableLookup(compiledFilename, 0, i+1, 3);
//    println("read '" + string + "'");
    
    if(string == filename)
    {
      string = TableLookup(compiledFilename, 0, i+1, 2);
      iLineOffset = int(string);
      break;
    }
  }
  
  if(iLineOffset == 0)
  {
    println("Map does not support PeZBOT waypoints");
    return;
  }
  
  for(i = 0; i < iWPFileCount; i++)
  {
    compiledFilename = "waypoints/PeZBOT_WP_" + i + ".csv";
    println("reading '" + compiledFilename);

    string = TableLookup(compiledFilename, 0, iLineOffset, 1);
//    println("read '" + string + "'");
      
    if(string != "")
    {
      break;
    }
  }
    
  while(1)
  {
    string = TableLookup(compiledFilename, 0, iLineOffset+level.waypointCount, 1);
    
//    println("read '" + string + "'");
    
    if(!isDefined(string) || string == "" || string == "end")
    {
      if(!isDefined(string) || string == "")
      {
        println("Map does not support PeZBOT waypoints");
      }
      else
      {
        println("PeZBOT waypoints loaded successfully");
      }
      return;
    }
    
    //new waypoint
    level.waypoints[level.waypointCount] = spawnstruct();
  
		tokens = strtok(string, " ");

    //read origin
		level.waypoints[level.waypointCount].origin = (atof(tokens[0]), atof(tokens[1]), atof(tokens[2]));

    string = TableLookup(compiledFilename, 0, iLineOffset+level.waypointCount, 2);
//    println("read '" + string + "'");
		tokens = strtok(string, " ");

		//read in child connectivity
		level.waypoints[level.waypointCount].children = [];
		level.waypoints[level.waypointCount].childCount = 0;
		level.waypoints[level.waypointCount].childCount = tokens.size;
		for(i = 0; i < level.waypoints[level.waypointCount].childCount; i++)
		{
		  level.waypoints[level.waypointCount].children[i] = atoi(tokens[i]);
		}

    //read Type
    level.waypoints[level.waypointCount].type = TableLookup(compiledFilename, 0, iLineOffset+level.waypointCount, 3);

    //increment waypoint counter
    level.waypointCount++;
  }
}

// debug draw spawns, domination flags, hqs, bombs etc..
DrawLOI(pos, code)
{

  line(pos + (20,0,0), pos + (-20,0,0), (1,0.75, 0));
  line(pos + (0,20,0), pos + (0,-20,0), (1,0.75, 0));
  line(pos + (0,0,20), pos + (0,0,-20), (1,0.75, 0));
  
  Print3d(pos, code, (1,0,0), 4);

}

// debug draw static waypoint list
DrawStaticWaypoints()
{
  while(1)
  {
    if(CanDebugDraw() && isDefined(level.waypoints) && isDefined(level.waypointCount) && level.waypointCount > 0)
    {
      wpDrawDistance = getdvarint("svr_pezbots_WPDrawRange");
    
      for(i = 0; i < level.waypointCount; i++)
      {
        if(isdefined(level.players) && isdefined(level.players[0]))
        {
          distance = distance(level.players[0].origin, level.waypoints[i].origin);
          if(distance > wpDrawDistance)
          {
            continue;
          }
        }
      
		color = (0,0,1);

        //red for unlinked wps
        if(level.waypoints[i].childCount == 0)
        {
          color = (1,0,0);
        }
        else
        if(level.waypoints[i].childCount == 1) //purple for dead ends
        {
          color = (1,0,1);
        }
        else
		if(level.waypoints[i].type == "climb") //yellow for climbing
        {
          color = (1,1,0);
        }
		else //green for linked
        {
          color = (0,1,0);
        }

        if(isdefined(level.players) && isdefined(level.players[0]))
        {
          distance = distance(level.waypoints[i].origin, level.players[0].origin);
          if(distance <= 30.0)
          {
            strobe = abs(sin(gettime()/10.0));
            color = (color[0]*strobe,color[1]*strobe,color[2]*strobe);
          }
        }

        line(level.waypoints[i].origin, level.waypoints[i].origin + (0,0,80), color);
        
        for(x = 0; x < level.waypoints[i].childCount; x++)
        {
          line(level.waypoints[i].origin + (0,0,5), level.waypoints[level.waypoints[i].children[x]].origin + (0,0,5), (0,0,1));
        }
//        print3d(level.waypoints[i].origin + (0,0,90), "Type: " + level.waypoints[i].type, (1,1,1), 2);
//        print3d(level.waypoints[i].origin + (0,0,100), "Pos: " + level.waypoints[i].origin[0] + ", " + level.waypoints[i].origin[1] + ", " + level.waypoints[i].origin[2], (1,1,1), 2);
//        print3d(level.waypoints[i].origin + (0,0,110), "Index: " + i, (1,1,1), 2);
      }
	  
	    if(isdefined(level.killpoints))
		{
			for(i = 0; i < level.killpointCount; i++)
			{
				if(isdefined(level.players) && isdefined(level.players[0]))
				{
					distance = distance(level.players[0].origin, level.killpoints[i].origin);
					//height = distance(level.players[0].origin[2], level.waypoints[i].origin[2]);
					if(distance > wpDrawDistance)
					{
						continue;
					}
				}
				
				color = (0,0,1);

				//red for unlinked wps
				if(level.killpoints[i].childCount == 0)
				{
					color = (0,0,0);
				}
				else
				if(level.killpoints[i].childCount == 1) //purple for dead ends
				{
					color = (1,0,1);
				}
				else //green for linked
				{
					color = (0,1,0);
				}

				if(isdefined(level.players) && isdefined(level.players[0]))
				{
					distance = distance(level.players[0].origin, level.killpoints[i].origin);
					if(distance <= 50.0)
					{
						strobe = abs(sin(gettime()/10.0));
						color = (color[0]*strobe,color[1]*strobe,color[2]*strobe);
					}
				}

				line(level.killpoints[i].origin, level.killpoints[i].origin + (0,0,80), color);
		
				for(x = 0; x < level.killpoints[i].childCount; x++)
				{
					line(level.killpoints[i].origin + (0,0,5), level.killpoints[level.killpoints[i].children[x]].origin + (0,0,5), (0,0,1));
				}
			}
			//DrawSpawnPoints(getentarray(level.killpoints, "classname"), "Killpoint");
		}
  
      //draw spawnpoints  
      DrawSpawnPoints(getentarray("mp_sab_spawn_axis", "classname"), "sabS");
      DrawSpawnPoints(getentarray("mp_sab_spawn_allies", "classname"), "sabS");
      DrawSpawnPoints(getentarray("mp_sab_spawn_axis_start", "classname"), "sabS");
      DrawSpawnPoints(getentarray("mp_sab_spawn_allies_start", "classname"), "sabS");
      DrawSpawnPoints(getentarray("mp_sd_spawn_attacker", "classname"), "sdS");
      DrawSpawnPoints(getentarray("mp_sd_spawn_defender", "classname"), "sdS");
      
      DrawSpawnPoints(getentarray("mp_dm_spawn", "classname"), "dmS");
      DrawSpawnPoints(getentarray("mp_tdm_spawn", "classname"), "tdmS");
      DrawSpawnPoints(getentarray("mp_dom_spawn", "classname"), "domS");

      //draw domination flags
	    DrawSpawnPoints(getEntArray("flag_primary", "targetname"), "F");
	    DrawSpawnPoints(getEntArray("flag_secondary", "targetname"), "F");

      //draw radios
      DrawSpawnPoints(getentarray("hq_hardpoint", "targetname"), "R");

      //draw bombzones
      DrawSpawnPoints(getEntArray("bombzone", "targetname"), "B");
      DrawSpawnPoints(getEntArray("sab_bomb_axis", "targetname"), "B");
      DrawSpawnPoints(getEntArray("sab_bomb_allies", "targetname"), "B");
    }
    // 013p: sin depuracion no hace falta dibujar cada frame
    if(CanDebugDraw())
        wait 0.001;
    else
        wait 0.5;
  }
}

DrawSpawnPoints(spawnpoints, code)
{
  if(isdefined(spawnpoints))
  {
	  for(i = 0; i < spawnpoints.size; i++)
	  {
		  spawnpoint = spawnpoints[i];

      DrawLOI(spawnpoint.origin, code);
    }
  }
}

// returns an index to the nearest static waypoint
GetNearestStaticWaypoint(pos)
{
    // Revival: cache por bot de waypoint cercano durante x ms para evitar barridos repetidos.
    if(isdefined(self.revivalNearestWpCacheTime) &&
       isdefined(self.revivalNearestWpCachePos) &&
       isdefined(self.revivalNearestWpCacheIndex))
    {
        if((gettime() - self.revivalNearestWpCacheTime) < 150 &&
           DistanceSquared(pos, self.revivalNearestWpCachePos) < 256)
        {
            return self.revivalNearestWpCacheIndex;
        }
    }

    if(!isDefined(level.waypoints) || level.waypointCount == 0)
    {
        return -1;
    }

    // 013p: busqueda con rejilla espacial (exacta). Solo si no es concluyente
    // se recorre la lista completa como antes.
    nearestWaypoint = PezAI_GridNearestWp(pos);

    if(nearestWaypoint < 0)
    {
        nearestDistance = 9999999999;
        for(i = 0; i < level.waypointCount; i++)
        {
            wpDistSq = DistanceSquared(pos, level.waypoints[i].origin);

            if(wpDistSq < nearestDistance)
            {
                nearestDistance = wpDistSq;
                nearestWaypoint = i;
            }
        }
    }
  
    self.revivalNearestWpCacheTime = gettime();
    self.revivalNearestWpCachePos = pos;
    self.revivalNearestWpCacheIndex = nearestWaypoint;
    return nearestWaypoint;
}

// returns true if there is any waypoint closer to pos than wpIndex
AnyWaypointCloser(pos, wpIndex)
{
    // Revival: reutiliza resultado por x ms si origen y objetivo no superan x u.
    if(isdefined(self.revivalCloserCacheTime) &&
       isdefined(self.revivalCloserCacheObjective) &&
       isdefined(self.revivalCloserCacheWaypoint) &&
       isdefined(self.revivalCloserCacheResult))
    {
        if((gettime() - self.revivalCloserCacheTime) < 100 &&
           self.revivalCloserCacheWaypoint == wpIndex &&
           DistanceSquared(self.revivalCloserCacheObjective, pos) < 1)
        {
            return self.revivalCloserCacheResult;
        }
    }

  if(!isDefined(level.waypoints) || level.waypointCount == 0)
  {
    self.revivalCloserCacheTime = gettime();
    self.revivalCloserCacheObjective = pos;
    self.revivalCloserCacheWaypoint = wpIndex;
    self.revivalCloserCacheResult = false;
    return false;
  }

  // 013p: basta con encontrar UN waypoint mas cerca del objetivo que el actual
  // (antes se recorrian todos para quedarse con el mas cercano y compararlo despues)
  currentDistance = DistanceSquared(pos, level.waypoints[wpIndex].origin);
  foundCloser = false;

  for(i = 0; i < level.waypointCount; i++)
  {
    if(DistanceSquared(pos, level.waypoints[i].origin) < currentDistance)
    {
      foundCloser = true;
      break;
    }
  }

  self.revivalCloserCacheTime = gettime();
  self.revivalCloserCacheObjective = pos;
  self.revivalCloserCacheWaypoint = wpIndex;
  self.revivalCloserCacheResult = foundCloser;

  return foundCloser;
}

// returns true if there is any waypoint closer to objPos than self.origin
AnyWaypointCloserToObjectiveThanMe(objPos)
{
  if(!isDefined(level.waypoints) || level.waypointCount == 0)
  {
    return false;
  }

    // 013p: reutiliza resultado por x ms si origen y objetivo cambian menos de x u.
  now = gettime();
  if(isDefined(self.pezCloserObjTime) && (now - self.pezCloserObjTime) < 300 && isDefined(self.pezCloserObjPos) && isDefined(self.pezCloserObjMe))
  {
    if(DistanceSquared(self.pezCloserObjPos, objPos) < 900 && DistanceSquared(self.pezCloserObjMe, self.origin) < 3600)
    {
      return self.pezCloserObjResult;
    }
  }

  result = false;
  limit = Distance(objPos, self.origin) - 50.0;

  if(limit > 0)
  {
    limitSq = limit * limit;

    for(i = 0; i < level.waypointCount; i++)
    {
      if(DistanceSquared(objPos, level.waypoints[i].origin) < limitSq)
      {
        result = true;
        break;
      }
    }
  }

  self.pezCloserObjTime = now;
  self.pezCloserObjPos = objPos;
  self.pezCloserObjMe = self.origin;
  self.pezCloserObjResult = result;

  return result;
}

// static waypoint follow goal, follows static waypoints
BotGoal_StaticWaypointFollowGoal()
{
  self endon("StaticWaypointFollowGoalComplete");
  self endon("disconnect");
  self endon("killed_player");

  if(!isDefined(level.waypoints) || level.waypointCount == 0)
  {
    self.currentGoal = "none";
    self.currentStaticWp = -1;
    self.previousStaticWp = -1;
    self notify("StaticWaypointFollowGoalComplete");
    return;
  }

  //reset flank direction
  self.flankSide = (randomIntRange(0,2) - 0.5) * randomFloatRange(0.2, 2.0);

  // Revival: monitor local de progreso hacia el waypoint actual.
  revivalProgressWp = -1;
  revivalProgressDist = 999999.0;
  revivalNoProgressTicks = 0;
  entryMoveStarted = false;

  while(1)
  {
    if(!isDefined(self.sessionstate) || self.sessionstate != "playing")
    {
      self.currentGoal = "none";
      self.currentStaticWp = -1;
      self.previousStaticWp = -1;
      self notify("StaticWaypointFollowGoalComplete");
      return;
    }

    //get waypoint nearest to ourselves
    if(self.currentStaticWp == -1)
    {
      self.currentStaticWp = GetNearestStaticWaypoint(self.origin);
    }

    if(!isdefined(self.currentStaticWp) || self.currentStaticWp < 0 || self.currentStaticWp >= level.waypointCount)
        {
          self.revivalPushTargetWp = -1;
          self.revivalPushTargetUntil = 0;
          self.pezPath = undefined;
          self.pezPathGoal = -1;
          self.currentGoal = "none";
          self.currentStaticWp = -1;
          self.previousStaticWp = -1;
          self notify("StaticWaypointFollowGoalComplete");
          return;
        }

    //get waypoint pos
    tempWp = level.waypoints[self.currentStaticWp].origin;

    //prevent enemy facing (mantener mira hacia amenaza cercana aunque aun este girando)
    closeThreat = (isDefined(self.bestTarget) && isDefined(self.bestTarget.sessionstate) && self.bestTarget.sessionstate == "playing" && (DistanceSquared(self.origin, self.bestTarget.origin) < 67600 || self AttackedMe(self.bestTarget)));
    if(self CanSeeTarget() || closeThreat)
    {
      self.bFaceNearestEnemy = true;
    }
    else
    {
      self.bFaceNearestEnemy = false;

      fwdDir = anglesToForward(self getplayerangles());
      moveDir = tempWp-self.origin;
      moveDir = VectorNormalize((moveDir[0], moveDir[1], 0));

      if(self.state == "climb")
      {
        trace = BulletTrace(self.origin+(moveDir*60.0), self.origin+(moveDir*-60.0), false, self);

        if(CanDebugDraw())
          line(self.origin+(moveDir*60.0), self.origin+(moveDir*-60.0), (0,1,0));

        if(trace["fraction"] < 1)
        {
          moveDir = trace["normal"];
          moveDir = (moveDir[0] * -1.0, moveDir[1] * -1.0, 0);

          if(CanDebugDraw())
            line(trace["position"], trace["position"]+(trace["normal"]*100.0), (1,0,0));
        }
      }

      //face movement direction
      self SetBotAngles(vectorToAngles(VectorNormalize(VectorSmooth(fwdDir, moveDir, 0.14))));
    }

    //clamp to xz plane
    distToWp = Distance((tempWp[0], tempWp[1], self.origin[2]), self.origin);

    // Fix zona muerta (5..28u): al entrar, moverse hacia el waypoint inicial si aun no se ha alcanzado
    if(!entryMoveStarted)
    {
      entryMoveStarted = true;
      if(self.state != "climb" && distToWp > (self.fMoveSpeed + 5.0))
      {
        self BotMove(tempWp, self.botwalkspeed);
        revivalProgressWp = self.currentStaticWp;
        revivalProgressDist = distToWp;
        revivalNoProgressTicks = 0;
        wait 0.1;
        continue;
      }
    }

    // Revival: recuperacion de atasco sin teletransporte; penaliza el enlace fallido y re-resuelve.
    if(self.state != "climb")
    {
      if(revivalProgressWp != self.currentStaticWp)
      {
        revivalProgressWp = self.currentStaticWp;
        revivalProgressDist = distToWp;
        revivalNoProgressTicks = 0;
      }
      else
      {
        if(distToWp < (revivalProgressDist - 6.0))
        {
          revivalProgressDist = distToWp;
          revivalNoProgressTicks = 0;
        }
        else
        {
          revivalNoProgressTicks++;
        }
      }

      if(revivalNoProgressTicks >= 12 && distToWp > (self.fMoveSpeed + 12.0))
      {
        failedWp = self.currentStaticWp;
        recoveryWp = -1;

        if(isDefined(self.previousStaticWp) && self.previousStaticWp >= 0 && self.previousStaticWp < level.waypointCount)
        {
          targetWpIdx = GetNearestStaticWaypoint(self.vObjectivePos);

          if(randomInt(2) == 1)
            wait 0.05;
          recoveryWp = AStarSearch(self.previousStaticWp, targetWpIdx, -1, failedWp);
        }

        if(isDefined(recoveryWp) && recoveryWp >= 0 && recoveryWp < level.waypointCount && recoveryWp != failedWp)
        {
          self.currentStaticWp = recoveryWp;
          revivalProgressWp = recoveryWp;
          revivalProgressDist = Distance((level.waypoints[recoveryWp].origin[0], level.waypoints[recoveryWp].origin[1], self.origin[2]), self.origin);
          revivalNoProgressTicks = 0;

          self BotMove(level.waypoints[recoveryWp].origin, 9.5);
        }
        else
        {
          self.revivalPushTargetWp = -1;
          self.revivalPushTargetUntil = 0;
          self.pezPath = undefined;
          self.pezPathGoal = -1;
          self.currentGoal = "none";
          self.currentStaticWp = -1;
          self.previousStaticWp = -1;
          revivalProgressWp = -1;
          revivalProgressDist = 999999.0;
          revivalNoProgressTicks = 0;
          self notify("StaticWaypointFollowGoalComplete");
          return;
        }
      }
    }
    else
    {
      revivalProgressWp = self.currentStaticWp;
      revivalProgressDist = distToWp;
      revivalNoProgressTicks = 0;
    }

    // Si BotMoveThread se corto antes de llegar (por colision o fMoveSpeed == 0), reintenta avanzar
    if(self.state != "climb" && distToWp > (self.fMoveSpeed + 5.0) && (!isDefined(self.fMoveSpeed) || self.fMoveSpeed <= 0 || !isDefined(self.vMoveTarget)))
    {
      walkSpeedStatic = self.botwalkspeed;
      if(!isDefined(walkSpeedStatic) || walkSpeedStatic <= 0)
        walkSpeedStatic = 6.0;
      self BotMove(tempWp, walkSpeedStatic);
    }

    if(distToWp <= (self.fMoveSpeed+5.0))
    {
      if(!AnyWaypointCloser(self.vObjectivePos, self.currentStaticWp))
      {
        self.currentGoal = "none";
        self.currentStaticWp = -1;
        self.previousStaticWp = -1;
        self notify("StaticWaypointFollowGoalComplete");
        return;
      }
      else
      {
        targetWpIdx = GetNearestStaticWaypoint(self.vObjectivePos);
        lastStaticWaypoint = self.currentStaticWp;

        // Escalona busquedas en multiplos reales del tick de 20 Hz (0.05 s)
        if(isDefined(self.revivalSpawnTime) && (gettime() - self.revivalSpawnTime) < 10000)
        {
          stagger = randomInt(4);
          if(stagger > 0)
            wait (stagger * 0.05);
        }
        else if(randomInt(2) == 1)
        {
          wait 0.05;
        }

        nextStaticWaypoint = self PezAI_NextWaypoint(self.currentStaticWp, targetWpIdx, self.previousStaticWp);
        self.previousStaticWp = self.currentStaticWp;
        self.currentStaticWp = nextStaticWaypoint;

        if(!isdefined(self.currentStaticWp) || self.currentStaticWp < 0 || self.currentStaticWp >= level.waypointCount)
        {
          self.revivalPushTargetWp = -1;
          self.revivalPushTargetUntil = 0;
          self.pezPath = undefined;
          self.pezPathGoal = -1;
          self.currentGoal = "none";
          self.currentStaticWp = -1;
          self.previousStaticWp = -1;
          self notify("StaticWaypointFollowGoalComplete");
          return;
        }

        tempWp = level.waypoints[self.currentStaticWp].origin;

        //initiate climbing only if LAST WAS a climbing waypoint AND CURRENT IS ALSO.
        if(lastStaticWaypoint != -1 && self.currentStaticWp != -1 && level.waypoints[self.currentStaticWp].type == "climb" && level.waypoints[lastStaticWaypoint].type == "climb")
        {
          tempWp = level.waypoints[self.currentStaticWp];
          self.stance = "climb";
          self.state = "climb";
          self.bClampToGround = false;
          self.bFaceNearestEnemy = false;
          self BotClimb(tempWp, 1.0);
        }
        else
        {
          if(self.state == "climb" || self.stance == "climb")
          {
            self.stance = "stand";
          }

          if(self.bFaceNearestEnemy)
          {
            self BotMove(tempWp, self.botwalkspeed);
          }
          else
          {
            self BotMove(tempWp, 12.5);
          }

          self.bClampToGround = true;
        }
      }
    }
    wait 0.1;
  }
}

// Initiates climbing
// Initiates climbing
BotClimb(_vMoveTarget, _fMoveSpeed)
{
    self endon("killed_player");
    self endon("disconnect");

    //cancel any previous moves
    self notify( "BotMovementComplete" );
    self endon("BotClimbComplete");

    _vMoveTarget.use = false;
    self.vMoveTarget = _vMoveTarget;
    self.fMoveSpeed = _fMoveSpeed;
    self.fBaseMoveSpeed = self.fMoveSpeed;
    self.bFaceNearestEnemy = false;
    if(isDefined(self.vMoveTarget.angles))
        self setplayerangles(self.vMoveTarget.angles);

    mover = spawn("script_origin", self.origin);
    self.attachmentMover = mover;
    self linkto(mover);
    self thread PezAI_CleanupClimbMover(mover, _vMoveTarget);

    if(isdefined(self.bIsBot))
    {
        self.bClampToGround = false;
        self freezecontrols(false);
        self.bShooting = false;
        self.bThrowingGrenade = false;
        height = self.vMoveTarget.origin[2] - self.origin[2] - 10;

        destOrg = self.origin + (0.0, 0.0, height);
        moveTime = distance(self.origin, destOrg) / 100.0;
        if(moveTime < 0.05)
            moveTime = 0.05;

        self SetAnim(self.weaponPrefix, "climb", "up");
        mover moveto(self.vMoveTarget.origin, moveTime, 0, 0);
        wait moveTime;

        self unlink();
        if(isDefined(mover))
            mover delete();
        self.attachmentMover = undefined;

        wait 0.05;
        self.state = "combat";
        self.stance = "stand";
        self.bClampToGround = true;
        self.fMoveSpeed = 4.5;
        self SetAnim(self.weaponPrefix, "stand", "walk");
        self freezecontrols(true);
    }
    else
    {
        self unlink();
        if(isDefined(mover))
            mover delete();
        self.attachmentMover = undefined;
    }

    self.vMoveTarget.use = true;
    self notify( "BotClimbComplete" );

    return;
}

PezAI_CleanupClimbMover(mover, wpTarget)
{
    self endon("BotClimbComplete");
    self common_scripts\utility::waittill_any("killed_player", "death", "BotReset", "disconnect");

    if(isDefined(self))
    {
        self unlink();
        if(isDefined(self.attachmentMover) && self.attachmentMover == mover)
            self.attachmentMover = undefined;
    }

    if(isDefined(mover))
        mover delete();

    if(isDefined(wpTarget))
        wpTarget.use = true;
}

// Devuelve cuantos bots apuntan a un waypoint (costo suave en cruces).
UpdateWaypointTrafficCache()
{
  while(1)
  {
    traffic = [];

    // 013p: usa la lista compartida de jugadores vivos y se refresca cada 0.25s (antes 0.1s)
    if(isDefined(level.pezAlive))
    {
      for(i = 0; i < level.pezAlive.size; i++)
      {
        player = level.pezAlive[i];

        if(isDefined(player) && isDefined(player.bIsBot) && player.bIsBot && isDefined(player.currentStaticWp) && player.currentStaticWp >= 0)
        {
          wpIdx = player.currentStaticWp;

          if(!isDefined(traffic[wpIdx]))
            traffic[wpIdx] = 1;
          else
            traffic[wpIdx]++;
        }
      }
    }

    level.revivalWaypointTraffic = traffic;

    wait 0.25;
  }
}

GetWaypointTraffic(wpIdx)
{
  if(isDefined(level.revivalWaypointTraffic) && isDefined(level.revivalWaypointTraffic[wpIdx]))
    return level.revivalWaypointTraffic[wpIdx];

  return 0;
}

// Selecciona esquive de combate entre hijos explicitos de wpIdx (menor puntuacion gana).
SelectSafeDodgeChild(wpIdx)
{
  if(!isDefined(level.waypoints) || wpIdx < 0 || wpIdx >= level.waypointCount)
  {
    return -1;
  }

  if(level.waypoints[wpIdx].childCount <= 0)
  {
    return -1;
  }

  bestChild = -1;
  bestScore = 9999999999;

  enemyDir = undefined;
  if(isDefined(self.bestTarget))
  {
    enemyDir = VectorNormalize((self.bestTarget.origin[0] - self.origin[0], self.bestTarget.origin[1] - self.origin[1], 0));
  }

  for(i = 0; i < level.waypoints[wpIdx].childCount; i++)
  {
    childWp = level.waypoints[wpIdx].children[i];
    score = GetWaypointTraffic(childWp) * 100.0;

    //Avoid immediately reversing to the previous node if this junction has another valid link.
    if(isDefined(self.previousStaticWp) && self.previousStaticWp != -1 && childWp == self.previousStaticWp && level.waypoints[wpIdx].childCount > 1)
    {
      score += 180.0;
    }

    //Prefer a lateral authored link during combat instead of charging straight at/away from the target.
    if(isDefined(enemyDir))
    {
      childDir = VectorNormalize((level.waypoints[childWp].origin[0] - self.origin[0], level.waypoints[childWp].origin[1] - self.origin[1], 0));
      score += abs(VectorDot(enemyDir, childDir)) * 70.0;
    }

    score += randomFloatRange(0.0, 20.0);

    if(score < bestScore)
    {
      bestScore = score;
      bestChild = childWp;
    }
  }

  return bestChild;
}

// AStarSearch, performs an astar search
/*

The best-established algorithm for the general searching of optimal paths is A* (pronounced ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¯ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¿ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â½A-starÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¯ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¿ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â½). 
This heuristic search ranks each node by an estimate of the best route that goes through that node. The typical formula is expressed as:

f(n) = g(n) + h(n)

where: f(n)is the score assigned to node n g(n)is the actual cheapest cost of arriving at n from the start h(n)is the heuristic 
estimate of the cost to the goal from n 

priorityqueue Open
list Closed

AStarSearch
   s.g = 0  // s is the start node
   s.h = GoalDistEstimate( s )
   s.f = s.g + s.h
   s.parent = null
   push s on Open
   while Open is not empty
      pop node n from Open  // n has the lowest f
      if n is a goal node 
         construct path 
         return success
      for each successor n' of n
         newg = n.g + cost(n,n')
         if n' is in Open or Closed,
          and n'.g < = newg
	       skip
         n'.parent = n
         n'.g = newg
         n'.h = GoalDistEstimate( n' )
         n'.f = n'.g + n'.h
         if n' is in Closed
            remove it from Closed
         if n' is not yet in Open
            push n' on Open
      push n onto Closed
   return failure // if no path found 
*/
RecordRevivalDeathWaypoint()
{
    if(!isDefined(self.bIsBot) || !self.bIsBot)
        return;

    wp = -1;
    if(isDefined(self.currentStaticWp) && self.currentStaticWp >= 0)
        wp = self.currentStaticWp;
    else if(isDefined(level.waypoints) && level.waypointCount > 0)
        wp = GetNearestStaticWaypoint(self.origin);

    if(wp < 0 || wp >= level.waypointCount)
        return;

    team = "";
    if(isDefined(self.pers["team"]))
        team = self.pers["team"];

    // PeZBOT 012p: mayor peso de peligro temporal tras muertes rapidas al reaparecer (decae en x s).
    spawnDeathMultiplier = 1.0;

    if(isDefined(self.revivalSpawnTime))
    {
        spawnLifeAge = gettime() - self.revivalSpawnTime;

        if(spawnLifeAge >= 0 && spawnLifeAge < 6000)
            spawnDeathMultiplier = 2.0;
        else if(spawnLifeAge >= 6000 && spawnLifeAge < 10000)
            spawnDeathMultiplier = 1.5;
    }

    AddRevivalDeathHeat(wp, team, 3.0 * spawnDeathMultiplier);

    for(i = 0; i < level.waypoints[wp].childCount; i++)
    {
        childWp = level.waypoints[wp].children[i];

        if(childWp >= 0 && childWp < level.waypointCount)
            AddRevivalDeathHeat(childWp, team, 1.25 * spawnDeathMultiplier);
    }
}

AddRevivalDeathHeat(wp, team, amount)
{
    now = gettime();
    if(team == "axis")
    {
        old = GetRevivalDeathHeat(wp, team);
        level.revivalDeathHeatAxis[wp] = old + amount;
        level.revivalDeathHeatTimeAxis[wp] = now;
    }
    else
    {
        old = GetRevivalDeathHeat(wp, team);
        level.revivalDeathHeatAllies[wp] = old + amount;
        level.revivalDeathHeatTimeAllies[wp] = now;
    }
}

GetRevivalDeathHeat(wp, team)
{
    heat = 0.0;
    stamp = 0;
    if(team == "axis")
    {
        if(isDefined(level.revivalDeathHeatAxis[wp])) heat = level.revivalDeathHeatAxis[wp];
        if(isDefined(level.revivalDeathHeatTimeAxis[wp])) stamp = level.revivalDeathHeatTimeAxis[wp];
    }
    else
    {
        if(isDefined(level.revivalDeathHeatAllies[wp])) heat = level.revivalDeathHeatAllies[wp];
        if(isDefined(level.revivalDeathHeatTimeAllies[wp])) stamp = level.revivalDeathHeatTimeAllies[wp];
    }

    if(heat <= 0.0 || stamp <= 0)
        return 0.0;

    age = gettime() - stamp;
    if(age >= 22000)
        return 0.0;

    return heat * (1.0 - (age / 22000.0));
}

AStarSearch(startWp, goalWp, previousWp, avoidFirstHopWp)
{
  // 013p / Revival: A* con diversidad de ruta en el primer salto y lista Open en arreglos paralelos (sin structs).

  if(startWp == goalWp)
  {
    return goalWp;
  }

  startOrigin = level.waypoints[startWp].origin;
  goalOrigin = level.waypoints[goalWp].origin;

  openF = [];
  openG = [];
  openWp = [];
  openHop = [];
  bestG = [];
  closedWp = [];
  parentOf = [];

  openF[0] = distance(startOrigin, goalOrigin);
  openG[0] = 0;
  openWp[0] = startWp;
  openHop[0] = -1;
  openSize = 1;
  bestG[startWp] = 0;

  // Revival 0.0.27-test: short-lived team death heat
  teamForDanger = "";
  if(isDefined(self.pers["team"])) teamForDanger = self.pers["team"];

  // Revival 0.0.28-test: opening-seconds spawn advance bias (solo sin objetivo activo)
  spawnBias = false;
  if(isDefined(self.revivalSpawnOrigin) && isDefined(self.revivalSpawnTime) && !isDefined(self.bestTarget) && (gettime() - self.revivalSpawnTime) < 10000)
  {
    spawnBias = true;
  }

  // Revival 0.0.29-test: human-sector memory bias (solo sin objetivo activo)
  guideBias = false;
  if(isDefined(self.revivalHumanGuidePos) && isDefined(self.revivalHumanGuideUntil) && gettime() < self.revivalHumanGuideUntil && !isDefined(self.bestTarget))
  {
    guideBias = true;
  }

  while(openSize > 0)
  {
    // nodo de menor f en Open
    bestNode = 0;
    highestPriority = openF[0];

    for(i = 1; i < openSize; i++)
    {
      if(openF[i] < highestPriority)
      {
        bestNode = i;
        highestPriority = openF[i];
      }
    }

    nWp = openWp[bestNode];
    nG = openG[bestNode];
    nHop = openHop[bestNode];

    // sacar el nodo de Open (intercambio con el ultimo)
    openSize--;
    if(bestNode != openSize)
    {
      openF[bestNode] = openF[openSize];
      openG[bestNode] = openG[openSize];
      openWp[bestNode] = openWp[openSize];
      openHop[bestNode] = openHop[openSize];
    }

    // A better duplicate may already have closed this waypoint.
    if(isDefined(closedWp[nWp]) && closedWp[nWp])
    {
      continue;
    }

    if(nWp == goalWp)
    {
      // 013p: se guarda el camino completo para reutilizarlo en los nodos de pasillo
      // (ver PezAI_NextWaypoint); en los cruces se vuelve a buscar como siempre
      rev = [];
      rev[0] = goalWp;
      revCount = 1;
      pathNode = goalWp;

      while(pathNode != startWp && revCount < 1500)
      {
        if(!isDefined(parentOf[pathNode]))
          break;

        pathNode = parentOf[pathNode];
        rev[revCount] = pathNode;
        revCount++;
      }

      if(pathNode == startWp)
      {
        pathArr = [];

        for(pi = 0; pi < revCount; pi++)
        {
          pathArr[pi] = rev[revCount - 1 - pi];
        }

        self.pezPath = pathArr;
        self.pezPathGoal = goalWp;
      }

      if(nHop != -1)
      {
        return nHop;
      }

      return goalWp;
    }

    closedWp[nWp] = true;

    nOrigin = level.waypoints[nWp].origin;
    nChildCount = level.waypoints[nWp].childCount;

    for(i = 0; i < nChildCount; i++)
    {
      childWp = level.waypoints[nWp].children[i];

      if(childWp < 0 || childWp >= level.waypointCount)
      {
        continue;
      }

      if(isDefined(closedWp[childWp]) && closedWp[childWp])
      {
        continue;
      }

      childOrigin = level.waypoints[childWp].origin;
      newg = nG + distance(nOrigin, childOrigin);

  // La diversidad de ruta aplica solo al primer salto para variar caminos en cruces.
      if(nWp == startWp)
      {
        // Stronger live traffic pressure than the previous 90-point cost.
        newg += (GetWaypointTraffic(childWp) * 175.0);

        // Revival 0.0.27-test: team death heat
        newg += (GetRevivalDeathHeat(childWp, teamForDanger) * 165.0);

        // Revival 0.0.28-test: prefer first hops that increase distance from this life's spawn
        if(spawnBias)
        {
          startFromSpawn = Distance(self.revivalSpawnOrigin, startOrigin);
          childFromSpawn = Distance(self.revivalSpawnOrigin, childOrigin);
          spawnAdvance = childFromSpawn - startFromSpawn;

          if(spawnAdvance > 0.0)
          {
            if(spawnAdvance > 240.0) spawnAdvance = 240.0;
            newg -= (spawnAdvance * 0.55);
          }
          else
          {
            if(spawnAdvance < -180.0) spawnAdvance = -180.0;
            newg += ((0.0 - spawnAdvance) * 0.45);
          }
        }

        // Revival 0.0.29-test: prefer first hops toward the remembered human sector
        if(guideBias)
        {
          guideStartDist = Distance(startOrigin, self.revivalHumanGuidePos);
          guideChildDist = Distance(childOrigin, self.revivalHumanGuidePos);
          guideAdvance = guideStartDist - guideChildDist;

          if(guideAdvance > 0.0)
          {
            if(guideAdvance > 180.0) guideAdvance = 180.0;
            newg -= (guideAdvance * 0.38 * self.revivalHumanGuideStrength);
          }
          else
          {
            if(guideAdvance < -140.0) guideAdvance = -140.0;
            newg += ((0.0 - guideAdvance) * 0.24 * self.revivalHumanGuideStrength);
          }
        }

        // Strongly discourage immediate reversal unless it is the only route.
        if(isDefined(previousWp) && previousWp != -1 && childWp == previousWp && level.waypoints[startWp].childCount > 1)
        {
          newg += 275.0;
        }

        // Stuck recovery can nominate one failed first hop. This is a penalty,
        // not a hard blacklist, so a genuinely mandatory authored route remains usable.
        if(isDefined(avoidFirstHopWp) && avoidFirstHopWp != -1 && childWp == avoidFirstHopWp && level.waypoints[startWp].childCount > 1)
        {
          newg += 900.0;
        }

        // Per-search variation. The heuristic still dominates clearly shorter
        // routes, but near-equal branches can now distribute a group naturally.
        newg += randomFloatRange(0.0, 135.0);
      }

      // Sparse best-G lookup replaces repeated PQExists/ListExists scans.
      if(isDefined(bestG[childWp]) && bestG[childWp] <= newg)
      {
        continue;
      }

      bestG[childWp] = newg;
      parentOf[childWp] = nWp;

      // Duplicates are allowed in Open when a better G is discovered. The
      // closed/bestG arrays cheaply discard stale copies when they are popped.
      openF[openSize] = newg + distance(childOrigin, goalOrigin);
      openG[openSize] = newg;
      openWp[openSize] = childWp;

      if(nWp == startWp)
      {
        openHop[openSize] = childWp;
      }
      else
      {
        openHop[openSize] = nHop;
      }

      openSize++;
    }
  }

  return -1;
}

// PQIsEmpty, returns true if empty
PQIsEmpty(Q, QSize)
{
  if(QSize <= 0)
  {
    return true;
  }
  
  return false;
}

// returns true if n exists in the pQ
PQExists(Q, n, QSize)
{
  for(i = 0; i < QSize; i++)
  {
    if(Q[i].wpIdx == n)
    {
      return true;
    }
  }
  
  return false;
}

// returns true if n exists in the list
ListExists(list, n, listSize)
{
  for(i = 0; i < listSize; i++)
  {
    if(list[i].wpIdx == n)
    {
      return true;
    }
  }
  
  return false;
}

// Sets a bot's objective position
// Sets a bot's objective position
SetObjectivePos(pos)
{
    dirToObjective = VectorNormalize(pos - self.origin);
    distToObj = distance(pos, self.origin);

    if(isdefined(level.minDistToObj))
        minDistToObj = level.minDistToObj;
    else
        minDistToObj = 200;

    if((level.gametype == "dm" || level.gametype == "war") && minDistToObj < 450)
        minDistToObj = 450;

    //if a long way away from our objective, flank it (acotado para no desviar el objetivo al extremo del mapa)
    if(distToObj >= minDistToObj)
    {
        flankDir = VectorCross((0,0,1), dirToObjective);
        flankOffset = distToObj * 0.25;
        if(flankOffset > 350.0)
            flankOffset = 350.0;

        self.vObjectivePos = pos + ((flankDir * flankOffset) * self.flankSide);

        //set to pos of nearest waypoint so that we dont try walk out of the level
        if(isDefined(level.waypoints) && level.waypointCount > 0)
        {
            wpIdx = GetNearestStaticWaypoint(self.vObjectivePos);
            if(wpIdx >= 0)
                self.vObjectivePos = level.waypoints[wpIdx].origin;
        }
    }
    else
    {
        self.vObjectivePos = pos;
    }
}

//returns true if stunned
IsStunned()
{
  if(isdefined(self.concussionEndTime) && self.concussionEndTime > gettime())
  {
//    print3d(self.origin, "stunned", (1,0,0), 2);
    return true;
  }

  return false;
}

// cast a ray from start to end through smoke, return false if cant see
SmokeTrace(start, end)
{
  for(g = 0; g < level.smokeListCount; g++)
  {
    if(level.smokeList[g].state == "smoking")
    {
      if(RaySphereIntersect(start, end, level.smokeList[g].origin, 300.0))
      {
//        line(start, end, (1,0,0));
        return false;  
      }
    }
  }

//  line(start, end, (0,1,0));
  
  return true;
}

AddToSmokeList()
{
  if(level.smokeListCount+1 > level.smokeList.size)
  {
    level.smokelist[level.smokelist.size] = spawnstruct();
  }

  level.smokeList[level.smokeListCount].grenade = self;
  level.smokeList[level.smokeListCount].state = "moving";
  level.smokeList[level.smokeListCount].stateTimer = gettime();
  level.smokeList[level.smokeListCount].origin = self.origin;
  
  level.smokeListCount++;
}

RemoveFromSmokeList(index)
{

  if(level.smokeListCount <= 0 || index >= level.smokeListCount || index < 0)
  {
    return;
  }

  for(i = index; i < level.smokeListCount-1; i++)
  {
    level.smokeList[i] = level.smokeList[i+1];
  }
  
  level.smokeListCount--;

}

UpdateSmokeList()
{
  while(1)
  {
    // 013p: solo se pide la lista de granadas cuando hay humo registrado, y una sola vez
    // por pasada (antes: un getentarray por cada humo y cada 0.05s, incluso sin humos)
    if(level.smokeListCount > 0)
    {
      grenades = getentarray("grenade", "classname");

      for(g = 0; g < level.smokeListCount; g++)
      {
        bGrenadeFound = false;

        //search grenade list for matching grenade entity
        for(i = 0; i < grenades.size; i++)
        {
          grenade = grenades[i];

          if(level.smokeList[g].grenade == grenade)
          {
            level.smokeList[g].origin = grenade.origin;
            bGrenadeFound = true;
            break;
          }
        }

        //grenade not found, so must be smoking or just exploded
        if(!bGrenadeFound)
        {
          switch(level.smokeList[g].state)
          {
            case "moving":
            {
              level.smokeList[g].state = "smoking";
              level.smokeList[g].stateTime = gettime();
              break;
            }

            case "smoking":
            {
              if((gettime()-level.smokeList[g].stateTime) > 11000)
              {
                RemoveFromSmokeList(g);
              }
              break;
            }
          }
        }
      }
    }

    wait 0.1;
  }
}

//segmento real, no recta infinita
RaySphereIntersect(start, end, spherePos, radius)
{
    dp = end - start;
    a = dp[0] * dp[0] + dp[1] * dp[1] + dp[2] * dp[2];

    if(a <= 0.0001)
        return (DistanceSquared(start, spherePos) <= (radius * radius));

    toSphere = spherePos - start;
    t = ((toSphere[0] * dp[0]) + (toSphere[1] * dp[1]) + (toSphere[2] * dp[2])) / a;
    if(t < 0.0)
        t = 0.0;
    else if(t > 1.0)
        t = 1.0;

    closest = start + (dp * t);
    return (DistanceSquared(closest, spherePos) <= (radius * radius));
}

soundMPChatter()
{
    wait 0.05;
	if(level.bot_battlechatter != 0)
	{
	    if(self.sessionstate == "playing" && level.botTalking == false)
	    {
			if(self.pers["team"] == "allies")
			{
			    if ( game["allies"] == "sas" )
				{
				    self thread botPlaySound("UK" + "_mp_chatter");
				}
				else
				self thread botPlaySound("US" + "_mp_chatter");
			}
			else
			if(self.pers["team"] == "axis")
			{
			    if ( game["axis"] == "russian" )
				{
				    self thread botPlaySound("RU" + "_mp_chatter");
				}
				else
				self thread botPlaySound("AB" + "_mp_chatter");
			}
	    }
	}
}

soundIdleChatter()
{
    wait 0.05;
	if(level.bot_battlechatter != 0)
	{
	    if(self.sessionstate == "playing" && level.botTalking == false)
	    {
			if(self.pers["team"] == "allies")
			{
			    if ( game["allies"] == "sas" )
				{
				    self thread botPlaySound("UK" + "_idlechatter");
				}
				else
				self thread botPlaySound("US" + "_idlechatter");
			}
			else
			if(self.pers["team"] == "axis")
			{
			    if ( game["axis"] == "russian" )
				{
				    self thread botPlaySound("RU" + "_idlechatter");
				}
				else
				self thread botPlaySound("AB" + "_idlechatter");
			}
	    }
	}
}

botPlaySound(sound1, sound2, pause)
{
    if(level.botTalking == true) return;
	level.botTalking = true;
    wait 0.05;
    self playSound(sound1);
    if(isdefined(pause)) wait pause;
	if(isdefined(sound2)) self playSound(sound2);
	wait 0.05;
    level.botTalking = false;
}

// PeZBOT 013p - Funciones PezAI_* (smart=x, awareness=x u, retreat=x).

// Cachea dvars en level para evitar lecturas por frame y por bot.
PezAI_RefreshConfig()
{
    level.pezSmart = (getdvarInt("svr_pezbots_smart") != 0);
    level.pezDebugDraw = (getdvarInt("svr_pezbots_drawdebug") >= 1);

    skill = getdvarFloat("svr_pezbots_skill");
    if(skill < 0.0)
        skill = 0.0;
    if(skill > 1.0)
        skill = 1.0;
    level.pezSkill = skill;

    awareness = getdvarInt("svr_pezbots_awareness");
    if(awareness < 0)
        awareness = 0;
    level.pezAwareness = awareness;

    // retirada para curarse (svr_pezbots_retreat 0 la desactiva)
    level.pezRetreatOn = true;
    if(getdvar("svr_pezbots_retreat") != "" && getdvarInt("svr_pezbots_retreat") == 0)
        level.pezRetreatOn = false;

    // la retirada para curarse solo tiene sentido si la salud se regenera
    level.pezRegen = true;
    if(getdvar("scr_player_healthregentime") != "" && getdvarFloat("scr_player_healthregentime") <= 0.0)
        level.pezRegen = false;

    // proteccion de aparicion: x s sin recibir dano al reaparecer (0 = desactivada)
    spawnProt = getdvarFloat("svr_pezbots_spawnprotect");
    if(spawnProt < 0.0)
        spawnProt = 0.0;
    level.pezSpawnProtMs = int(spawnProt * 1000.0);
    level.pezSpawnProtBots = (getdvarInt("svr_pezbots_spawnprotect_bots") != 0);

}

PezAI_ConfigWatcher()
{
    for(;;)
    {
        PezAI_RefreshConfig();
        wait 1.0;
    }
}

// Lista compartida de jugadores vivos (refresco cada x s); validar sessionstate al usar.
PezAI_PlayerCache()
{
    level.pezAlive = [];

    for(;;)
    {
        alive = [];
        players = getentarray("player", "classname");

        for(i = 0; i < players.size; i++)
        {
            p = players[i];

            if(!isDefined(p) || !isDefined(p.sessionstate) || p.sessionstate != "playing")
                continue;

            alive[alive.size] = p;
        }

        level.pezAlive = alive;

        wait 0.1;
    }
}

// Inicializa el estado de IA de cada bot (hilo principal y respawn).
PezAI_InitBotState()
{
    self.pezTrackEnt = undefined; 
    self.pezTrackPos = undefined; 
    self.pezTrackTime = 0;
    
    self.pezVisTime = [];
    self.pezVisRes = [];
    self.pezNextScan = 0;
    self.pezLastNoteTime = 0;

    self.pezAcqTarget = undefined;
    self.pezAcquireTime = 0;
    self.pezReactMs = 0;
    self.pezLastLosTime = 0;
    self.pezNextFireTime = 0;

    self.pezLastSeenPos = undefined;
    self.pezLastSeenTime = 0;
    self.pezLastSeenEnt = undefined;
    self.pezLastSeenDisp = undefined;

    self.pezHuntPos = undefined;
    self.pezHuntTarget = undefined;
    self.pezHuntUntil = 0;
    self.pezAwareKnown = true;

    self.pezRetreating = false;
    self.pezRetreatWp = -1;
    self.pezRetreatUntil = 0;
    self.pezRetreatCooldown = 0;
    self.pezRetreatHolding = false;
    self.pezRetreatFrac = randomFloatRange(0.20, 0.32);
    self.pezNeverRetreat = (randomInt(100) < 55);
    self.pezLastJitterTime = 0;
    self.pezCombatKeepWeaponUntil = 0;
    self.pezLastHealth = self.health;
    self.pezLastHurtTime = 0;

    self.pezSepTick = 0;
    self.pezSepDir = (0,0,0);
    self.pezSepCount = 0;

    self.pezDomFlag = -1;
    self.pezDomNext = 0;

    self.pezSnapTurnUntil = 0;
    self.pezAmbushReactUntil = 0;
    self.pezShotFromBehindTime = 0;
    self.pezCombatCrouchUntil = 0;
    self.pezCombatCrouchCooldown = 0;
    self.pezHeardTime = [];
    self.pezHighAngleNext = [];
    self.pezHighAngleRes = [];
    self.pezHighAngleType = [];
    self.pezAimHeadUntil = 0;
    self.pezAimHeadNext = 0;
    self.pezStrafeUntil = 0;

    if(!isDefined(self.revivalUtilityBias))
        self.revivalUtilityBias = randomIntRange(20, 81);
    self.revivalNextUtilityTime = gettime() + randomIntRange(1500, 5000);

    self.pezWasDown = false;
}

// Limpia solo el estado transitorio de IA (llamado desde BotReset).
PezAI_ResetTransient()
{
    self.pezRetreating = false;
    self.pezRetreatHolding = false;
    self.pezRetreatWp = -1;
    self.pezHuntPos = undefined;
    self.pezHuntTarget = undefined;
    self.pezHuntUntil = 0;
    self.pezDomFlag = -1;
    self.pezDomNext = 0;
    self.pezSnapTurnUntil = 0;
    self.pezAmbushReactUntil = 0;
    self.pezShotFromBehindTime = 0;
    self.pezCombatCrouchUntil = 0;
    self.pezCombatCrouchCooldown = 0;
    self.pezHeardTime = [];
    self.pezHighAngleNext = [];
    self.pezHighAngleRes = [];
    self.pezHighAngleType = [];
    self.pezAimHeadUntil = 0;
    self.pezAimHeadNext = 0;
    self.pezStrafeUntil = 0;
    self.pezNextFireTime = 0;
    self.pezPath = undefined;
    self.pezPathGoal = -1;
}

// Reinicia estado de IA dependiente de la vida/spawn al reaparecer.
PezAI_OnRespawn()
{
    now = gettime();

    self notify("BotMovementComplete");
    self notify("BotClimbComplete");
    if(isDefined(self.attachmentMover))
    {
        self unlink();
        self.attachmentMover delete();
        self.attachmentMover = undefined;
    }

    self StopShooting();
    self BotGoal_ClearGoals();

    self.state = "combat";
    self.stance = "stand";
    self.bClampToGround = true;
    self.bFaceNearestEnemy = true;
    self.previousStaticWp = -1;
    self.bombActionTimer = 0;
    self.bPlantingBomb = false;
    self.bMeleeAttacking = false;
    self.bSpamAnims = false;
    self.bFollowTheLeader = false;
    self.bHoldPosition = false;
    self.bSuppressingFire = false;
    self.vMoveTarget = undefined;
    self.fMoveSpeed = 0.0;
    self.fBaseMoveSpeed = 0.0;
    self.pezVisTime = undefined;
    self.pezVisRes = undefined;
    self.pezSepTick = 0;
    self.pezSepDir = (0,0,0);
    self.pezSepCount = 0;
    self.buggyBotCounter = 0;
    self.pezConsecutiveResets = 0;
    self.pezResetAnchorOrigin = undefined;
    self.pezLastResetTime = 0;
    self.lastOrigin = self.origin;
    self.vObjectivePos = self.origin;
    self.vDodgeObjective = undefined;
    self.vRevivalMoveDirection = undefined;
    self.vRevivalMoveTarget = undefined;
    self.pezPath = undefined;
    self.pezPathGoal = -1;
    self.bestTarget = undefined;

    // evita recordar un enemigo visto antes de morir o quedar aturdido tras reaparecer
    self.fTargetMemory = now - 15000;
    self.rememberedTarget = undefined;
    self.concussionEndTime = 0;

    // limpia caches de waypoints de la vida anterior
    self.revivalNearestWpCacheTime = undefined;
    self.revivalCloserCacheTime = undefined;
    self.pezCloserObjTime = undefined;
    self.pezObjTime = undefined;
    self.pezObjApplied = undefined;
    self.pezObjFor = undefined;

    self.revivalSpawnOrigin = self.origin;
    self.revivalSpawnTime = now;
    self.revivalPushTargetWp = -1;
    self.revivalPushTargetUntil = 0;
    self.revivalHumanGuideWp = -1;
    self.revivalHumanGuidePos = undefined;
    self.revivalHumanGuideUntil = 0;
    self.revivalHumanGuideNextCheck = now + randomIntRange(1200, 3000);
    self.revivalHumanGuideStrength = 0.0;
    self.revivalLastAttacker = undefined;
    self.revivalLastAttackerPos = undefined;
    self.revivalLastAttackerTime = 0;

    self.flankSide = (randomIntRange(0,2) - 0.5) * 2.0;
    self.iShouldCrouch = randomIntRange(0,2);

    if(isDefined(self.pezAssignedPerk) && getDvar("scr_game_perks") == "1" && getDvar("svr_pezbots_useperks") == "1")
        self setPerk(self.pezAssignedPerk);

    if(isDefined(level.pezSkill) && level.pezSkill >= 0.5)
        self setPerk("specialty_bulletaccuracy");

    self PezAI_InitBotState();
    self SetAnim(self.weaponPrefix, self.stance, "craim");
}

// Cuenta companeros activos (excluye al propio bot).
PezAI_IsTeammate(p)
{
    if(!isDefined(p) || p == self)
        return false;

    if(level.pezIsDM)
        return false;

    if(!isDefined(self.pers["team"]) || !isDefined(p.pers["team"]))
        return false;

    return (p.pers["team"] == self.pers["team"]);
}

// Cache de vision por par bot-objetivo (validez x ms).
// Cache de vision por par bot-objetivo (mas reactiva a corta distancia).
PezAI_PlayerVisible(p, now)
{
    if(!isDefined(p) || p PezAI_IsSpawnProtected())
        return false;

    if(!isDefined(self.pezVisTime))
    {
        self.pezVisTime = [];
        self.pezVisRes = [];
    }

    num = p getEntityNumber();
    cacheMs = 100;
    if(DistanceSquared(self.origin, p.origin) < 122500)
        cacheMs = 45;

    if(isDefined(self.pezVisTime[num]) && (now - self.pezVisTime[num]) < cacheMs)
    {
        return self.pezVisRes[num];
    }

    res = self PezAI_ComputeVisible(p);

    self.pezVisTime[num] = now;
    self.pezVisRes[num] = res;

    return res;
}

// Reglas de vision: elimina punto ciego a quemarropa y respalda traza al torso.
PezAI_ComputeVisible(p)
{
    if(p.sessionstate != "playing")
        return false;

    if(self maps\mp\_flashgrenades::isFlashbanged())
        return false;

    if(!(p IsBeingObvious(self)))
        return false;

    distSq = DistanceSquared(self.origin, p.origin);
    eyePos = self GetEyePos();
    targetEye = p GetEyePos();

    pNum = p getEntityNumber();
    now = gettime();
    attackedMe = self AttackedMe(p);
    heardRecently = (isDefined(self.pezHeardTime) && isDefined(self.pezHeardTime[pNum]) && (now - self.pezHeardTime[pNum]) < 1200);

    // Detecta si el objetivo esta sobre el bot con un angulo vertical muy pronunciado
    deltaZ = targetEye[2] - eyePos[2];
    horizDist = Distance((eyePos[0], eyePos[1], 0), (targetEye[0], targetEye[1], 0));
    isHighSteep = (deltaZ > 70.0 && deltaZ > (horizDist * 0.72));
    isVerySteep = (deltaZ > 110.0 && deltaZ > (horizDist * 1.15));

    // A <= 110u (12100 u^2) detecta presencia cercana en 360 grados si hay linea de vision;
    // entre 110u y 320u usa vision periferica moderada (0.0).
    if(distSq > 12100 && !attackedMe && !heardRecently)
    {
        fwdDir = anglestoforward(self getplayerangles());
        dirToTarget = vectorNormalize(targetEye - eyePos);

        minDot = 0.25;
        if(distSq < 102400)
            minDot = 0.0;

        if(vectorDot(fwdDir, dirToTarget) <= minDot)
            return false;
    }

    // Dificulta detectar enemigos muy por encima (angulo pronunciado), salvo si disparan o por suerte
    if(isHighSteep)
    {
        if(!isDefined(self.pezHighAngleNext))
        {
            self.pezHighAngleNext = [];
            self.pezHighAngleRes = [];
            self.pezHighAngleType = [];
        }

        // Si el bot ya estaba mirando hacia arriba hacia esa zona, la deteccion es normal
        curAng = self getplayerangles();
        curPitch = curAng[0];
        alreadyLookingUp = (curPitch < -25.0);

        pIsFiringAbove = false;
        if(isDefined(p.bIsBot) && p.bIsBot)
            pIsFiringAbove = ((isDefined(p.bShooting) && p.bShooting) || (isDefined(p.bThrowingGrenade) && p.bThrowingGrenade));
        else
            pIsFiringAbove = p AttackButtonPressed();

        if(attackedMe)
        {
            if(!alreadyLookingUp)
                self.pezHighAngleType[pNum] = "attacked";
            else
                self.pezHighAngleType[pNum] = "normal";
        }
        else if(pIsFiringAbove || heardRecently)
        {
            // Al disparar desde arriba suele detectarlo, con reaccion distinta
            if(!alreadyLookingUp)
                self.pezHighAngleType[pNum] = "firing";
            else
                self.pezHighAngleType[pNum] = "normal";
        }
        else if(!alreadyLookingUp)
        {
            // Sin disparo: un humano mira al frente; solo a veces lo detecta por suerte
            if(!isDefined(self.pezHighAngleNext[pNum]) || now >= self.pezHighAngleNext[pNum])
            {
                luckyChance = 20;
                if(isVerySteep)
                    luckyChance = 10;

                if(randomInt(100) < luckyChance)
                {
                    self.pezHighAngleRes[pNum] = true;
                    self.pezHighAngleType[pNum] = "lucky";
                    self.pezHighAngleNext[pNum] = now + randomIntRange(1800, 2800);
                }
                else
                {
                    self.pezHighAngleRes[pNum] = false;
                    self.pezHighAngleType[pNum] = "none";
                    self.pezHighAngleNext[pNum] = now + randomIntRange(1200, 2000);
                }
            }

            if(!self.pezHighAngleRes[pNum])
                return false;
        }
        else
        {
            self.pezHighAngleType[pNum] = "normal";
        }
    }
    else if(isDefined(self.pezHighAngleType))
    {
        self.pezHighAngleType[pNum] = "normal";
    }

    if(distSq > 19600 && !SmokeTrace(eyePos, targetEye))
        return false;

    visTrace = bullettrace(eyePos, targetEye, false, self);

    if(visTrace["fraction"] == 1)
    {
        if(CanDebugDraw())
        {
            line(eyePos, visTrace["position"], (0,1.0,0));
        }
        return true;
    }

    // Respaldo al torso si la cabeza esta tapada parcialmente a corta/media distancia
    if(distSq < 490000)
    {
        targetBody = p.origin + (0,0,36);
        visTraceBody = bullettrace(eyePos, targetBody, false, self);
        if(visTraceBody["fraction"] == 1)
        {
            if(CanDebugDraw())
            {
                line(eyePos, visTraceBody["position"], (0,1.0,0));
            }
            return true;
        }
    }

    if(CanDebugDraw())
    {
        line(eyePos, visTrace["position"], (1,0,0));
    }

    return false;
}

// CanSeeTarget mejorado: traza real cada x ms y memoria corta de x s al ultimo punto visto.
PezAI_CanSeeTargetSmart()
{
    tgt = self.bestTarget;
    now = gettime();

    if(self PezAI_PlayerVisible(tgt, now))
    {
        self.fTargetMemory = now;
        self.rememberedTarget = tgt;
        self PezAI_NoteSighting(tgt, now);
        return true;
    }

    if((now - self.fTargetMemory) < 1800 && isDefined(self.rememberedTarget) && self.rememberedTarget == tgt && self.rememberedTarget.sessionstate == "playing")
    {
        return true;
    }

    self.rememberedTarget = undefined;
    return false;
}

// Registra avistamiento real: reaccion, ultimo punto visto y aviso al equipo.
PezAI_NoteSighting(tgt, now)
{
    if(self.pezLastNoteTime == now)
        return;
    self.pezLastNoteTime = now;

    // adquisicion nueva (otro objetivo o perdido > x s)
    if(!isDefined(self.pezAcqTarget) || self.pezAcqTarget != tgt || (now - self.pezLastLosTime) > 1200)
    {
        self.pezAcqTarget = tgt;
        self.pezAcquireTime = now;

        // Reaccion humana (~210-340 ms visual en skill 1.0, ~170-270 ms bajo fuego, ~260-420 ms por la espalda)
        react = randomIntRange(210, 340) + int((1.0 - level.pezSkill) * 280.0);
        if(self AttackedMe(tgt))
            react = int(react * 0.80);
        if(isDefined(self.pezShotFromBehindTime) && (now - self.pezShotFromBehindTime) < 1000)
            react = randomIntRange(260, 420) + int((1.0 - level.pezSkill) * 240.0);

        // Reaccion distinta cuando el enemigo esta en altura con angulo pronunciado
        tgtNum = tgt getEntityNumber();
        if(isDefined(self.pezHighAngleType) && isDefined(self.pezHighAngleType[tgtNum]))
        {
            haType = self.pezHighAngleType[tgtNum];
            if(haType == "lucky")
                react = int(react * 1.65) + randomIntRange(120, 260);
            else if(haType == "firing")
                react = int(react * 1.35) + randomIntRange(70, 160);
            else if(haType == "attacked")
                react = int(react * 1.25) + randomIntRange(40, 110);
        }

        self.pezReactMs = react;
    }

    self.pezLastLosTime = now;
    self.pezLastSeenPos = tgt.origin;
    self.pezLastSeenTime = now;
    self.pezLastSeenEnt = tgt;

    if(isDefined(tgt.pezDisp))
        self.pezLastSeenDisp = tgt.pezDisp;
    else
        self.pezLastSeenDisp = (0,0,0);

    // aviso al equipo (no en FFA)
    if(!level.pezIsDM && isDefined(self.pers["team"]))
    {
        t = self.pers["team"];

        if(!isDefined(level.pezSightTime[t]) || (now - level.pezSightTime[t]) > 500 || level.pezSightEnt[t] == tgt)
        {
            level.pezSightPos[t] = tgt.origin;
            level.pezSightTime[t] = now;
            level.pezSightEnt[t] = tgt;
        }
    }
}

// Devuelve la ultima posicion vista por un companero en los ultimos x s, o undefined.
PezAI_GetTeamSightPos(now)
{
    if(level.pezIsDM || !isDefined(self.pers["team"]))
        return undefined;

    t = self.pers["team"];

    if(!isDefined(level.pezSightTime[t]))
        return undefined;

    if((now - level.pezSightTime[t]) > 6000)
        return undefined;

    if(isDefined(level.pezSightEnt[t]) && level.pezSightEnt[t] PezAI_IsSpawnProtected())
        return undefined;

    return level.pezSightPos[t];
}

// Cache de CanSee() con validez de x ms.
PezAI_CanSeeCached(target)
{
    now = gettime();

    if(isDefined(self.pezCsTarget) && self.pezCsTarget == target && isDefined(self.pezCsTime) && (now - self.pezCsTime) < 150)
    {
        return self.pezCsRes;
    }

    res = self CanSee(target);

    self.pezCsTarget = target;
    self.pezCsTime = now;
    self.pezCsRes = res;

    return res;
}

// Reaccion humana: espera tiempo de reaccion y limita fuego de supresion tras perder vista.
PezAI_CanFireNow()
{
    if(!level.pezSmart)
        return true;

    if(!isDefined(self.bestTarget) || !isDefined(self.pezAcquireTime) || !isDefined(self.pezReactMs))
        return true;

    now = gettime();

    if((now - self.pezAcquireTime) < self.pezReactMs)
        return false;

    if(isDefined(self.pezLastLosTime) && (now - self.pezLastLosTime) > 1100)
        return false;

    return true;
}

// Hilo de percepcion/apuntado: apunta cada x s y evalua amenaza cada x s.
PezAI_TargetTick()
{
    if(self.sessionstate != "playing")
        return;

    now = gettime();

    needRescan = (!isDefined(self.pezNextScan) || now >= self.pezNextScan || !isDefined(self.bestTarget) || !isDefined(self.bestTarget.sessionstate) || self.bestTarget.sessionstate != "playing" || self.bestTarget PezAI_IsSpawnProtected());
    if(needRescan)
    {
        interval = 240 - int(level.pezSkill * 120.0);
        if(isDefined(level.chopper) && interval > 100)
            interval = 100;

        self.pezNextScan = now + interval + randomInt(20);
        self PezAI_ScanThreats(now);
    }

    if(isDefined(self.bFaceNearestEnemy) && self.bFaceNearestEnemy && isDefined(self.bestTarget) && !self IsStunned())
    {
        self PezAI_AimTick(now);
    }
}

// Seleccion de amenaza entre los x mas cercanos: prioriza visibles/atacantes con inercia.
PezAI_ScanThreats(now)
{
    players = level.pezAlive;
    self.hasChopperTarget = false;

    candP = [];
    candD = [];
    candN = 0;

    for(i = 0; i < players.size; i++)
    {
        p = players[i];

        if(!isDefined(p) || p == self)
            continue;

        if(self PezAI_IsTeammate(p))
            continue;

        if(p.sessionstate != "playing")
            continue;

        if(p PezAI_IsSpawnProtected())
            continue;

        dSq = DistanceSquared(self.origin, p.origin);

        slot = candN;
        if(candN >= 6)
        {
            if(dSq >= candD[candN - 1])
                continue;
            slot = candN - 1;
        }
        else
        {
            candN++;
        }

        while(slot > 0 && candD[slot - 1] > dSq)
        {
            candD[slot] = candD[slot - 1];
            candP[slot] = candP[slot - 1];
            slot--;
        }

        candD[slot] = dSq;
        candP[slot] = p;
    }

    if(candN <= 0)
    {
        self.bestTarget = undefined;
        return;
    }

    // Asegura que un atacante reciente por la espalda/flanco siempre entre en evaluacion aunque haya > 6 jugadores cerca
    if(isDefined(self.revivalLastAttacker) && isDefined(self.revivalLastAttackerTime) && (now - self.revivalLastAttackerTime) < 2500)
    {
        att = self.revivalLastAttacker;
        if(isDefined(att) && att != self && isDefined(att.sessionstate) && att.sessionstate == "playing" && !self PezAI_IsTeammate(att) && !att PezAI_IsSpawnProtected())
        {
            foundAtt = false;
            for(c = 0; c < candN; c++)
            {
                if(candP[c] == att)
                {
                    foundAtt = true;
                    break;
                }
            }
            if(!foundAtt)
            {
                if(candN < 6)
                {
                    candP[candN] = att;
                    candD[candN] = DistanceSquared(self.origin, att.origin);
                    candN++;
                }
                else
                {
                    candP[candN - 1] = att;
                    candD[candN - 1] = DistanceSquared(self.origin, att.origin);
                }
            }
        }
    }

    maxRange = 999999.0;
    if(isDefined(self.maxEngageRange))
        maxRange = self.maxEngageRange;

    best = undefined;
    bestScore = 999999999.0;
    bestVis = false;
    anyVisible = false;

    for(c = 0; c < candN; c++)
    {
        p = candP[c];
        targetDist = Distance(self.origin, p.origin);
        score = targetDist;
        attacked = self AttackedMe(p);
        vis = false;

        // Oido tactico: detecta disparos cercanos (< 1600u, humanos y bots) o movimiento cercano (< 420u)
        if(level.pezSkill >= 0.5 && (targetDist <= maxRange || targetDist < 420.0))
        {
            pIsFiring = false;
            if(isDefined(p.bIsBot) && p.bIsBot)
                pIsFiring = ((isDefined(p.bShooting) && p.bShooting) || (isDefined(p.bThrowingGrenade) && p.bThrowingGrenade));
            else
                pIsFiring = p AttackButtonPressed();

            isShootingNear = (targetDist < 1600.0 && pIsFiring);
            isMovingNear = (targetDist < 420.0 && isDefined(p.fVelSquared) && p.fVelSquared > 16.0);
            if(isShootingNear || isMovingNear)
            {
                if(!isDefined(self.pezHeardTime))
                    self.pezHeardTime = [];
                self.pezHeardTime[p getEntityNumber()] = now;
            }
        }

        if(targetDist <= maxRange || targetDist < 420.0)
            vis = self PezAI_PlayerVisible(p, now);

        if(vis)
        {
            score = score * 0.30;
            if(targetDist < 300.0)
                score = score * 0.45;
            anyVisible = true;
        }
        else if(attacked)
        {
            score = score * 0.60;
        }
        else if(targetDist < 220.0)
        {
            score = score * 0.65;
        }

        if(isDefined(self.revivalLastAttacker) && self.revivalLastAttacker == p && isDefined(self.revivalLastAttackerTime) && (now - self.revivalLastAttackerTime) < 1500)
            score = score * 0.55;

        if(isDefined(self.bestTarget) && p == self.bestTarget)
            score = score * 0.85;

        if(isDefined(p.health) && p.health < 45)
            score = score * 0.9;

        if(score < bestScore)
        {
            bestScore = score;
            best = p;
            bestVis = vis;
        }
    }

    self.bestTarget = best;
    if(isDefined(best) && bestVis)
        self PezAI_NoteSighting(best, now);

    // helicoptero enemigo a la vista y ningun jugador enemigo visible: atacar al helicoptero
    if(!anyVisible && isDefined(level.chopper) && self CanSee(level.chopper) && level.chopper.currentstate != "leaving" && level.chopper.currentstate != "crashing")
    {
        if(Distance(self.origin, level.chopper.origin) < 4000 && self IsEnemyChopper())
        {
            level.chopper.position = level.chopper.origin + common_scripts\utility::vectorScale(anglesToForward(level.chopper.angles),55);
            self.hasChopperTarget = true;
        }
    }
}

// Apuntado progresivo con anticipacion, ultimo punto visto y dispersion dinamica (mayor en los primeros x s).
PezAI_AimTick(now)
{
    eyePos = self GetEyePos();
    skill = level.pezSkill;
    spread = 0.0;
    targetPos = undefined;

    if(self.hasChopperTarget)
    {
        targetPos = level.chopper.position + (0,0,-15);
        self.hasChopperTarget = false;
        spread = 0.5;
    }
    else
    {
        tgt = self.bestTarget;
        vis = self PezAI_PlayerVisible(tgt, now);

        // Dispersion angular humana (evita punteria de laser en skill alto)
        spread = 1.15 + ((1.0 - skill) * 3.0);

        if(vis)
        {
            targetPos = tgt GetTargetablePos();
            tgtDist = Distance(self.origin, tgt.origin);

            // Punteria extremadamente rara a pecho superior en skill muy alto (reduce headshots)
            if(skill >= 0.85 && tgtDist < 750)
            {
                headChance = 1;
                if(skill >= 0.95)
                    headChance = 2;

                headPos = tgt getEye() - (0,0,10);
                if(isDefined(tgt.bIsBot) && tgt.bIsBot && isDefined(tgt.stance) && tgt.stance == "crouch")
                    headPos = tgt.origin + (0,0,35);

                if(isDefined(self.pezAimHeadUntil) && now < self.pezAimHeadUntil)
                {
                    targetPos = headPos;
                }
                else if(!isDefined(self.pezAimHeadNext) || now >= self.pezAimHeadNext)
                {
                    if(randomInt(250) < headChance)
                    {
                        self.pezAimHeadUntil = now + randomIntRange(80, 140);
                        self.pezAimHeadNext = self.pezAimHeadUntil + randomIntRange(9000, 14000);
                        targetPos = headPos;
                    }
                    else
                    {
                        self.pezAimHeadNext = now + 4500;
                    }
                }
            }

            tgtStep = (0, 0, 0);
            if(isDefined(self.pezTrackEnt) && self.pezTrackEnt == tgt && isDefined(self.pezTrackPos) && isDefined(self.pezTrackTime))
            {
                dt = now - self.pezTrackTime;
                if(dt > 0 && dt <= 150)
                {
                    rawDelta = tgt.origin - self.pezTrackPos;
                    rawStep = (rawDelta[0] * (50.0 / dt), rawDelta[1] * (50.0 / dt), 0);
                    if(DistanceSquared((0, 0, 0), rawStep) <= 900.0)
                        tgtStep = rawStep;
                }
            }
            self.pezTrackEnt = tgt;
            self.pezTrackPos = tgt.origin;
            self.pezTrackTime = now;

            // Compensacion parcial del retraso del suavizado alineada con smoothGain humano
            g = 0.24 + (0.18 * skill);
            leadTicks = ((2.0 - g) / (2.0 * g)) * 0.45;
            if(leadTicks > 0.65)
                leadTicks = 0.65;

            leadVec = tgtStep * leadTicks;
            if(DistanceSquared((0, 0, 0), leadVec) > 144.0) // 12.0^2
                leadVec = VectorNormalize(leadVec) * 12.0;

            targetPos = targetPos + leadVec;

            spread = spread + (tgtDist * (0.00018 + ((1.0 - skill) * 0.0003)));

            if(isDefined(self.pezAcquireTime))
            {
                acq = now - self.pezAcquireTime;
                if(acq < 400)
                    spread = spread + (((400 - acq) / 400.0) * (1.5 * (1.0 - (skill * 0.4))));
            }
        }
        else if(isDefined(self.pezLastSeenEnt) && self.pezLastSeenEnt == tgt && isDefined(self.pezLastSeenPos) && isDefined(self.pezLastSeenTime) && (now - self.pezLastSeenTime) < 4000)
        {
            self.pezTrackEnt = undefined;
            elapsed = now - self.pezLastSeenTime;
            if(elapsed > 800)
                elapsed = 800;

            drift = (0,0,0);
            if(isDefined(self.pezLastSeenDisp))
                drift = self.pezLastSeenDisp * (elapsed / 100.0) * 0.6;

            targetPos = self.pezLastSeenPos + (0,0,34) + (drift[0], drift[1], 0);
            spread = spread + 0.8;
        }
        else if(isDefined(self.revivalLastAttacker) && self.revivalLastAttacker == tgt && isDefined(self.revivalLastAttackerPos) && isDefined(self.revivalLastAttackerTime) && (now - self.revivalLastAttackerTime) < 4500)
        {
            self.pezTrackEnt = undefined;
            targetPos = self.revivalLastAttackerPos + (0,0,34);
            spread = spread + 1.0;
        }
        else
        {
            self.pezTrackEnt = undefined;
            targetPos = tgt GetTargetablePos();
            spread = spread + 1.4;
        }
    }

    targetAngles = vectorToAngles(VectorNormalize(targetPos - eyePos));
    curAngles = self getplayerangles();

    // Resta el jitter del tick anterior para que no se acumule como deriva aleatoria
    if(isDefined(self.pezLastJitterTime) && (now - self.pezLastJitterTime) <= 100 && isDefined(self.pezLastJitterP) && isDefined(self.pezLastJitterY))
    {
        curAngles = (curAngles[0] - self.pezLastJitterP, curAngles[1] - self.pezLastJitterY, 0);
    }

    pitchDiff = targetAngles[0] - curAngles[0];
    while(pitchDiff > 180.0) pitchDiff -= 360.0;
    while(pitchDiff < -180.0) pitchDiff += 360.0;

    yawDiff = targetAngles[1] - curAngles[1];
    while(yawDiff > 180.0) yawDiff -= 360.0;
    while(yawDiff < -180.0) yawDiff += 360.0;

    // Giro humano (hasta 22 deg/tick en skill 1.0; 28 deg/tick si le disparan por la espalda)
    maxDegPerTick = 10.0 + (12.0 * skill);
    if(isDefined(self.pezSnapTurnUntil) && now < self.pezSnapTurnUntil && abs(yawDiff) > 25.0)
        maxDegPerTick = 14.0 + (14.0 * skill);

    smoothGain = 0.24 + (0.18 * skill);
    if(abs(yawDiff) > 40.0)
        smoothGain = 0.48;

    yawStep = Clamp(maxDegPerTick * -1.0, yawDiff * smoothGain, maxDegPerTick);
    maxPitchStep = maxDegPerTick * 0.75;
    if(pitchDiff < -22.0)
        maxPitchStep = maxPitchStep * 0.65;
    pitchStep = Clamp(maxPitchStep * -1.0, pitchDiff * smoothGain, maxPitchStep);

    stepMag = abs(yawStep) + abs(pitchStep);
    if(stepMag > 16.0)
        spread = spread + ((stepMag / 60.0) * (0.75 - (0.35 * skill)));

    // Compensa la perdida de specialty_bulletaccuracy cuando un humano sostiene sniper
    if(getdvarFloat("perk_weapSpreadMultiplier") < 0.1)
        spread = spread * 0.45;

    newPitch = Clamp(-85.0, curAngles[0] + pitchStep, 85.0);
    newYaw = curAngles[1] + yawStep;
    angles = (newPitch, newYaw, 0);

    if(spread > 0 && self.bShooting)
    {
        // En CoD4 pitch positivo apunta hacia abajo; sesgo leve para reducir headshots accidentales
        jP = randomfloatrange(spread * -0.55, spread);
        jY = randomfloatrange(spread * -1.0, spread);
        angles = (Clamp(-85.0, angles[0] + jP, 85.0), angles[1] + jY, 0);
        self.pezLastJitterP = jP;
        self.pezLastJitterY = jY;
        self.pezLastJitterTime = now;
    }
    else
    {
        self.pezLastJitterTime = 0;
    }

    self SetBotAngles(angles);
}

// Persecucion: fija objetivo con incertidumbre mantenida x-x s y respeta radio de conocimiento en TDM/FFA.
PezAI_SetHuntObjective()
{
    if(!isDefined(self.bestTarget))
        return false;

    if(!level.pezSmart)
    {
        //comportamiento original: ir al waypoint mas cercano al enemigo
        tempObjectivePos = self.bestTarget.origin;
        if(isDefined(level.waypoints) && level.waypointCount > 0)
        {
            wpIdx = GetNearestStaticWaypoint(self.bestTarget.origin);
            if(wpIdx >= 0)
                tempObjectivePos = level.waypoints[wpIdx].origin;
        }
        self SetObjectivePos(tempObjectivePos);
        return true;
    }

    huntPos = self PezAI_GetHuntPos();
    if(!isDefined(huntPos))
        return false;

    now = gettime();

    // Recalcula SetObjectivePos cada x ms si no cambio el objetivo.
    if(isDefined(self.pezObjApplied) && isDefined(self.pezObjFor) && DistanceSquared(self.pezObjFor, huntPos) < 1.0 && DistanceSquared(self.pezObjApplied, self.vObjectivePos) < 1.0 && (now - self.pezObjTime) < 300)
        return true;

    self SetObjectivePos(huntPos);

    self.pezObjApplied = self.vObjectivePos;
    self.pezObjFor = huntPos;
    self.pezObjTime = now;

    return true;
}

PezAI_HuntBestTarget()
{
    if(!isDefined(self.bestTarget))
        return;

    if(self PezAI_SetHuntObjective())
        self PathToObjective();
    else
        self TryForwardPressure();
}

PezAI_GetHuntPos()
{
    tgt = self.bestTarget;
    now = gettime();

    if(isDefined(self.pezHuntPos) && isDefined(self.pezHuntTarget) && self.pezHuntTarget == tgt && now < self.pezHuntUntil)
    {
        if(DistanceSquared(self.origin, tgt.origin) > 122500)
            return self.pezHuntPos;
    }

    targetDist = Distance(self.origin, tgt.origin);
    basePos = tgt.origin;

    // radio de conocimiento: solo TDM/FFA y solo si el mapa tiene waypoints (para poder explorar)
    if((level.gametype == "war" || level.gametype == "dm") && level.pezAwareness > 0 && isDefined(level.waypoints) && level.waypointCount > 0)
    {
        // histeresis para que el bot no alterne entre cazar y explorar en el limite del radio
        inRange = false;
        if(isDefined(self.pezAwareKnown) && self.pezAwareKnown)
            inRange = (targetDist <= (level.pezAwareness * 1.25));
        else
            inRange = (targetDist <= (level.pezAwareness * 0.9));

        self.pezAwareKnown = inRange;

        if(!inRange)
        {
            if(isDefined(self.pezLastSeenEnt) && self.pezLastSeenEnt == tgt && isDefined(self.pezLastSeenPos) && (now - self.pezLastSeenTime) < 8000)
            {
                //lo vi yo hace poco
                basePos = self.pezLastSeenPos;
            }
            else
            {
                sightPos = self PezAI_GetTeamSightPos(now);

                if(!isDefined(sightPos))
                    return undefined;

                //un companero lo vio hace poco
                basePos = sightPos;
            }
        }
    }

    // incertidumbre: crece con la distancia, desaparece si lo vi hace < x s
    noise = targetDist * 0.10;
    if(noise > 380.0)
        noise = 380.0;
    if(isDefined(self.pezLastSeenTime) && (now - self.pezLastSeenTime) < 1500)
        noise = 0.0;

    if(noise > 0.0)
        basePos = basePos + (randomFloatRange(noise * -1.0, noise), randomFloatRange(noise * -1.0, noise), 0);

    pos = basePos;
    if(isDefined(level.waypoints) && level.waypointCount > 0)
    {
        wpIdx = GetNearestStaticWaypoint(basePos);
        if(wpIdx >= 0)
            pos = level.waypoints[wpIdx].origin;
    }

    holdMs = randomIntRange(1100, 2400);
    if(targetDist < 450)
        holdMs = randomIntRange(500, 900);

    self.pezHuntPos = pos;
    self.pezHuntTarget = tgt;
    self.pezHuntUntil = now + holdMs;

    return pos;
}

// Retirada para curarse cuando tiene poca salud; si lo acorralan a < x u, pelea.
PezAI_UpdateRetreat(now)
{
    if(!isDefined(self.pezRetreating))
        self.pezRetreating = false;

    hp = self.health;
    if(!isDefined(self.pezLastHealth))
        self.pezLastHealth = hp;
    if(hp < self.pezLastHealth)
        self.pezLastHurtTime = now;
    self.pezLastHealth = hp;

    if(!level.pezRegen || !level.pezRetreatOn)
    {
        self.pezRetreating = false;
        return;
    }

    // mientras trepa una escalera no se toca nada: BotClimb corre dentro del hilo de la ruta
    // y limpiar las rutas a mitad de la escalada dejaria al bot atascado
    if(self.state == "climb")
        return;

    maxHp = 100;
    if(isDefined(self.maxhealth) && self.maxhealth > 0)
        maxHp = self.maxhealth;
    frac = (hp * 1.0) / maxHp;

    if(self.pezRetreating)
    {
        if(frac >= 0.8 || now > self.pezRetreatUntil)
            self PezAI_EndRetreat(now, 8000);
        return;
    }

    if(self.pezNeverRetreat || now < self.pezRetreatCooldown)
        return;

    shotFromBehind = (isDefined(self.pezShotFromBehindTime) && (now - self.pezShotFromBehindTime) < 1000);
    retreatThreshold = self.pezRetreatFrac;
    if(shotFromBehind && retreatThreshold < 0.35)
        retreatThreshold = 0.35;

    if(frac > retreatThreshold)
        return;

    if((now - self.pezLastHurtTime) > 3500)
        return;

    // con enemigo visible sigue peleando; se retira al romper contacto, recibir fuego sin verlo o ser emboscado por la espalda
    if(!shotFromBehind && isDefined(self.pezLastLosTime) && (now - self.pezLastLosTime) < 700)
        return;

    if(self.state == "climb" || self.bombActionTimer != 0 || self.bThrowingGrenade || self.bPlantingBomb)
        return;

    hideWp = self PezAI_PickHideWp();
    if(hideWp < 0)
    {
        self.pezRetreatCooldown = now + 4000;
        return;
    }

    self.pezRetreating = true;
    self.pezRetreatWp = hideWp;
    self.pezRetreatUntil = now + 7500;
    self.pezRetreatHolding = false;
    self BotGoal_ClearGoals();
}

PezAI_EndRetreat(now, cooldownMs)
{
    self.pezRetreating = false;
    self.pezRetreatHolding = false;
    self.pezRetreatWp = -1;
    self.pezRetreatCooldown = now + cooldownMs;
    self BotGoal_ClearGoals();
}

PezAI_RetreatTick()
{
    now = gettime();

    // trepando: la escalada manda (ver PezAI_UpdateRetreat)
    if(self.state == "climb")
        return;

    if(self.pezRetreatWp < 0 || self.pezRetreatWp >= level.waypointCount)
    {
        self PezAI_EndRetreat(now, 4000);
        return;
    }

    targetVisible = false;
    if(isDefined(self.bestTarget))
        targetVisible = self CanSeeTarget();

    // acorralado: enemigo a la vista muy cerca -> mejor pelear que dar la espalda
    if(targetVisible && Distance(self.origin, self.bestTarget.origin) < 230)
    {
        self PezAI_EndRetreat(now, 5000);
        return;
    }

    if(targetVisible)
    {
        // retirada combativa
        self.bFaceNearestEnemy = true;
        if(self IsFacingAtTarget(self.bestTarget) && self PezAI_CanFireNow() && !self.bestTarget PezAI_IsSpawnProtected())
            self thread ShootWeapon();
        else
            self StopShooting();
    }
    else
    {
        self StopShooting();
    }

    wpPos = level.waypoints[self.pezRetreatWp].origin;
    flatDist = Distance((wpPos[0], wpPos[1], self.origin[2]), self.origin);

    if(flatDist > 70)
    {
        self.pezRetreatHolding = false;
        self.vObjectivePos = wpPos;
        self PathToObjective();
    }
    else
    {
        // ya esta a cubierto: quieto, mirando hacia donde vendra el enemigo, mientras se cura
        if(!self.pezRetreatHolding)
        {
            self BotGoal_ClearGoals();
            self.pezRetreatHolding = true;
        }

        self.vObjectivePos = self.origin;
        self.buggyBotCounter = 0;
        self.bFaceNearestEnemy = true;
    }
}

// Busca waypoint de escondite (BFS hasta x saltos / x nodos, <= x trazas) lejos y oculto del enemigo.
PezAI_PickHideWp()
{
    if(!isDefined(level.waypoints) || level.waypointCount <= 0)
        return -1;

    now = gettime();
    threat = undefined;

    hasSeenTarget = (isDefined(self.pezLastSeenEnt) && isDefined(self.pezLastSeenPos) && isDefined(self.pezLastSeenTime) && (now - self.pezLastSeenTime) < 8000 && (!isDefined(self.bestTarget) || self.pezLastSeenEnt == self.bestTarget));
    hasRecentAttacker = (isDefined(self.revivalLastAttackerPos) && isDefined(self.revivalLastAttackerTime) && (now - self.revivalLastAttackerTime) < 4500);

    if(hasRecentAttacker && (!hasSeenTarget || self.revivalLastAttackerTime >= self.pezLastSeenTime))
        threat = self.revivalLastAttackerPos;
    else if(hasSeenTarget)
        threat = self.pezLastSeenPos;
    else if(isDefined(self.bestTarget) && isDefined(self.bestTarget.origin))
        threat = self.bestTarget.origin;
    else if(isDefined(self.revivalLastAttackerPos))
        threat = self.revivalLastAttackerPos;

    if(!isDefined(threat))
        return -1;

    startWp = GetNearestStaticWaypoint(self.origin);
    if(startWp < 0)
        return -1;

    team = "";
    if(isDefined(self.pers["team"]))
        team = self.pers["team"];

    threatEye = threat + (0,0,60);
    meToThreatSq = DistanceSquared(self.origin, threat);

    queue = [];
    depth = [];
    visited = [];
    queue[0] = startWp;
    depth[0] = 0;
    visited[startWp] = true;
    qHead = 0;
    qTail = 1;

    bestWp = -1;
    bestScore = -999999.0;
    traces = 0;

    while(qHead < qTail && qTail < 28)
    {
        cur = queue[qHead];
        curDepth = depth[qHead];
        qHead++;

        wp = level.waypoints[cur];

        if(isDefined(wp.type) && wp.type == "climb")
            continue;

        if(cur != startWp)
        {
            cpos = wp.origin;
            candMeDist = Distance(cpos, self.origin);

            // ni demasiado cerca ni demasiado lejos, y sin acercarse a la amenaza
            if(candMeDist >= 120 && candMeDist <= 1100 && DistanceSquared(cpos, threat) >= (meToThreatSq * 0.6))
            {
                score = Distance(cpos, threat) * 0.35;
                score = score - (candMeDist * 0.25);
                score = score - (GetWaypointTraffic(cur) * 90.0);
                score = score - (GetRevivalDeathHeat(cur, team) * 140.0);

                if(traces < 7)
                {
                    traces++;
                    tr = bulletTrace(threatEye, cpos + (0,0,55), false, undefined);
                    if(tr["fraction"] < 0.97)
                        score = score + 420.0;
                }

                score = score + randomFloatRange(0.0, 60.0);

                if(score > bestScore)
                {
                    bestScore = score;
                    bestWp = cur;
                }
            }
        }

        if(curDepth < 3)
        {
            for(c = 0; c < wp.childCount; c++)
            {
                child = wp.children[c];

                if(child < 0 || child >= level.waypointCount)
                    continue;

                if(isDefined(visited[child]))
                    continue;

                visited[child] = true;
                queue[qTail] = child;
                depth[qTail] = curDepth + 1;
                qTail++;
            }
        }
    }

    return bestWp;
}

// Domination: reparte bots entre banderas enemigas/neutrales (penaliza x u por aliado y bonifica x u la actual).
PezAI_PickDomFlag()
{
    smart = (isDefined(level.pezSmart) && level.pezSmart);
    now = gettime();

    if(smart && isDefined(self.pezDomFlag) && self.pezDomFlag >= 0 && self.pezDomFlag < level.flags.size && isDefined(self.pezDomNext) && now < self.pezDomNext)
    {
        if((level.flags[self.pezDomFlag] getFlagTeam()) != self.pers["team"])
            return self.pezDomFlag;
    }

    closestFlag = -1;
    closestFlagDistance = 9999999999;

    for(i = 0; i < level.flags.size; i++)
    {
        flagTeam = level.flags[i] getFlagTeam();

        if(flagTeam != self.pers["team"])
        {
            flagDist = Distance(self.origin, level.flags[i].origin);

            if(smart)
            {
                flagDist = flagDist + (self PezAI_FlagLoad(i) * 450.0);

                if(isDefined(self.pezDomFlag) && self.pezDomFlag == i)
                    flagDist = flagDist - 150.0;
            }

            if(flagDist < closestFlagDistance)
            {
                closestFlag = i;
                closestFlagDistance = flagDist;
            }
        }
    }

    self.pezDomFlag = closestFlag;
    self.pezDomNext = now + 600;

    return closestFlag;
}

PezAI_FlagLoad(flagIdx)
{
    load = 0;
    players = level.pezAlive;

    for(j = 0; j < players.size; j++)
    {
        m = players[j];

        if(!self PezAI_IsTeammate(m))
            continue;

        if(isDefined(m.bIsBot) && m.bIsBot && isDefined(m.pezDomFlag) && m.pezDomFlag == flagIdx)
            load++;
    }

    return load;
}

// Rejilla espacial de waypoints (celdas de x u); busqueda exacta por anillos (fallback lineal en dev o si retorna -1).
PezAI_BuildWpGrid()
{
    grid = [];
    cellSize = 384.0;

    for(i = 0; i < level.waypointCount; i++)
    {
        o = level.waypoints[i].origin;
        key = (int((o[0] + 32768.0) / cellSize) * 256) + int((o[1] + 32768.0) / cellSize);

        if(!isDefined(grid[key]))
            grid[key] = [];

        n = grid[key].size;
        grid[key][n] = i;
    }

    level.pezWpGrid = grid;
    level.pezWpGridCount = level.waypointCount;
}

PezAI_GridScanCell(gx, gy, pos)
{
    cell = level.pezWpGrid[(gx * 256) + gy];

    if(!isDefined(cell))
        return;

    for(k = 0; k < cell.size; k++)
    {
        wpDistSq = DistanceSquared(pos, level.waypoints[cell[k]].origin);

        if(wpDistSq < level.pezGridBestD)
        {
            level.pezGridBestD = wpDistSq;
            level.pezGridBest = cell[k];
        }
    }
}

PezAI_GridNearestWp(pos)
{
    // en modo dev los waypoints cambian en vivo, y con pocos waypoints el barrido lineal es mas barato
    if(level.pezDevMode || level.waypointCount < 80)
        return -1;

    if(!isDefined(level.pezWpGrid) || !isDefined(level.pezWpGridCount) || level.pezWpGridCount != level.waypointCount)
        PezAI_BuildWpGrid();

    cellSize = 384.0;
    cx = int((pos[0] + 32768.0) / cellSize);
    cy = int((pos[1] + 32768.0) / cellSize);

    level.pezGridBest = -1;
    level.pezGridBestD = 999999999999.0;
    proven = false;

    // anillos de celdas alrededor de la celda del punto (solo el perimetro de cada anillo)
    for(ring = 0; ring <= 6; ring++)
    {
        if(ring == 0)
        {
            PezAI_GridScanCell(cx, cy, pos);
        }
        else
        {
            for(t = ring * -1; t <= ring; t++)
            {
                PezAI_GridScanCell(cx + t, cy - ring, pos);
                PezAI_GridScanCell(cx + t, cy + ring, pos);

                if(t > (ring * -1) && t < ring)
                {
                    PezAI_GridScanCell(cx - ring, cy + t, pos);
                    PezAI_GridScanCell(cx + ring, cy + t, pos);
                }
            }
        }

        // ningun waypoint exterior puede estar mas cerca que ring*cellSize
        if(level.pezGridBest >= 0)
        {
            reach = ring * cellSize;

            if(level.pezGridBestD <= (reach * reach))
            {
                proven = true;
                break;
            }
        }
    }

    if(!proven)
        return -1;

    return level.pezGridBest;
}

// Siguiente waypoint reutilizando ruta en nodos de pasillo; recalcula A* en cruces.
PezAI_NextWaypoint(curWp, goalWp, prevWp)
{
    if(isDefined(self.pezPath) && isDefined(self.pezPathGoal) && self.pezPathGoal == goalWp && curWp >= 0 && curWp < level.waypointCount)
    {
        cc = level.waypoints[curWp].childCount;
        passThrough = false;

        if(cc == 1)
        {
            passThrough = true;
        }
        else if(cc == 2 && isDefined(prevWp) && prevWp != -1)
        {
            if(level.waypoints[curWp].children[0] == prevWp || level.waypoints[curWp].children[1] == prevWp)
                passThrough = true;
        }

        if(passThrough)
        {
            path = self.pezPath;

            for(i = 0; i < path.size - 1; i++)
            {
                if(path[i] == curWp)
                {
                    nextWp = path[i + 1];

                    // el enlace tiene que existir de verdad
                    for(c = 0; c < cc; c++)
                    {
                        if(level.waypoints[curWp].children[c] == nextWp)
                            return nextWp;
                    }

                    break;
                }
            }
        }
    }

    return AStarSearch(curWp, goalWp, prevWp, -1);
}

// 013p: cuerpo original de TargetBestEnemy (usado cuando smart=0).
PezAI_LegacyTargetTick()
{
		players = getentarray("player", "classname");
		nearestTarget = undefined;
		self.hasChopperTarget = undefined;
		nearestDistance = 9999999999;
		
		if(players.size > 0/* && (!level.gameEnded/* || !level.inPrematchPeriod)*/)
		{
		    for(i = 0; i < players.size; i++)
		    {
			    player = players[i];
			    if(self IsEnemy(player) && isdefined(player.sessionstate) && player.sessionstate == "playing")
			    {
			        if(player PezAI_IsSpawnProtected())
                        continue;

			        tempDist = DistanceSquared(self.origin, player.origin);

    // Revival: cachea visibilidad/amenaza en esta pasada.
                    playerAttackedMe = self AttackedMe(player);
                    playerVisible = false;
                    if(playerAttackedMe)
                    {
                        playerVisible = self CanSee(player);
                    }

			        //if closer or attacked me and can see, then set nearest
			        if(tempDist < nearestDistance || (playerAttackedMe && playerVisible))
			        {
			            self.hasChopperTarget = false;
						if(isDefined(nearestTarget))
			            {   //if something has shot at me and i can see it, dont wanna go any further
                            nearestAttackedMe = self AttackedMe(nearestTarget);
                            nearestVisible = false;
                            if(nearestAttackedMe)
                            {
                                nearestVisible = self CanSee(nearestTarget);
                            }

			                if(!(nearestAttackedMe && nearestVisible))
			                {
			                    nearestDistance = tempDist;
			                    nearestTarget = player;
								self.hasChopperTarget = false;
			                }
			            }
			            else //just set nearest target
			            {
			                nearestDistance = tempDist;
			                nearestTarget = player;
							self.hasChopperTarget = false;
			            }
			        }
					else
					if((!playerAttackedMe && !playerVisible) && isdefined(level.chopper) && self CanSee(level.chopper) && (level.chopper.currentstate != "leaving" || level.chopper.currentstate != "crashing"))
					{
					    tempChopperDist = Distance(self.origin, level.chopper.origin);
						if(tempChopperDist < 4000 && self IsEnemyChopper())
						{
						    nearestDistance = tempDist;
			                nearestTarget = player;
							level.chopper.position = level.chopper.origin + common_scripts\utility::vectorScale(anglesToForward(level.chopper.angles),55);
							self.hasChopperTarget = true;
						}
						else //just set nearest target
			            {
			                nearestDistance = tempDist;
			                nearestTarget = player;
							self.hasChopperTarget = false;
			            }
					}
			    }
			}
		  
		    self.bestTarget = nearestTarget;
		
		    //only face if allowed
            if(self.bFaceNearestEnemy && isdefined(self.bestTarget) && !self IsStunned()/*  && (!level.gameEnded || !level.inPrematchPeriod)*/)
            {
                skillBias = 0.0;
				if(self.hasChopperTarget)
				{
				    targetPos = level.chopper.position + (0,0,-15);
					self.hasChopperTarget = false;
					skill = 1;
				}
				else
				{
				    targetPos = self.bestTarget GetTargetablePos();
				
				    //trace to see if we can actually see our target, if not decrease accuracy heaps
                    visTrace = bullettrace(self GetEyePos(), self.bestTarget GetEyePos(), false, self);
                    if(visTrace["fraction"] != 1)
                    {
                        skillBias = 2.0;        

                        //get more innacurate over time
                        if(isDefined(self.rememberedTarget))
                        {
	                        skillBias = 2.0 + ((gettime() - self.fTargetMemory) / 3000.0) * 10.0;
	                    }
                    }
					skill = ((1.0 - Clamp(0.0, getdvarFloat("svr_pezbots_skill"), 1.0)) * 5.0) + skillBias;
				}
        
		        //calc direction of nearest target
			    targetDirection = VectorNormalize(targetPos - self GetEyePos());
        
                angles = vectorToAngles(VectorNormalize(VectorSmooth(anglesToForward(self getplayerangles()), targetDirection, 0.16)));
                //spray and pray depending on skill
                if(skill > 0 && self.bShooting && self.hasChopperTarget)
				{
				    angles = angles;
				}
				else
				if(skill > 0 && self.bShooting)
                {
                    angles = (angles[0]+randomfloatrange(skill*-1.0, skill), angles[1]+randomfloatrange(skill*-1.0, skill), angles[2]+randomfloatrange(skill*-1.0, skill));
                }
        
                self SetBotAngles(angles);
			}
	    }	
}

/*
===============================================================================
 Funcion: HookSniperDamage()
 Proposito:
   Intercepta (hook) el sistema de dano original del juego para redirigirlo
   hacia la funcion personalizada SniperCallback_PlayerDamage.

 Funcionamiento:
   1. Espera en ciclos de 0.05s (1 frame de servidor) hasta que el juego base
      defina level.callbackPlayerDamage.
   2. Espera 1 frame extra como margen de seguridad para evitar que los scripts
      nativos sobrescriban el cambio al iniciar la partida.
   3. Verifica que el hook no este aplicado ya (evita bucles infinitos).
   4. Guarda la funcion original en level.origCallbackPlayerDamage y asigna
      la nueva funcion personalizada.

 Uso:
   Debe llamarse una vez al inicio del mapa o modo de juego desde init().
===============================================================================
*/
HookSniperDamage()
{
    while (!isDefined(level.callbackPlayerDamage))
        wait 0.05;

    wait 0.05;

    if (level.callbackPlayerDamage != ::SniperCallback_PlayerDamage)
    {
        level.origCallbackPlayerDamage = level.callbackPlayerDamage;
        level.callbackPlayerDamage = ::SniperCallback_PlayerDamage;
    }
}

/*
===============================================================================
 Funcion: SniperCallback_PlayerDamage(...)
 Proposito:
   Evalua cada impacto recibido por un jugador (self) y fuerza una muerte
   instantanea (1000 de dano) unicamente si el atacante es un jugador humano
   disparando con M40A3 o Remington 700.

 Parametros (enviados automaticamente por el motor del juego):
   - eInflictor   : Entidad que causo el dano (jugador, proyectil, vehiculo).
   - eAttacker    : Entidad atacante responsable del disparo.
   - iDamage      : Cantidad de dano base calculada por el juego.
   - iDFlags      : Banderas internas del tipo de dano (penetracion, etc.).
   - sMeansOfDeath: Metodo de muerte (ej. "MOD_RIFLE_BULLET", "MOD_HEAD_SHOT").
   - sWeapon      : Nombre interno del arma utilizada (ej. "m40a3_mp").
   - vPoint       : Coordenadas exactas del impacto en el mapa.
   - vDir         : Vector de direccion desde donde vino el disparo.
   - sHitLoc      : Zona del cuerpo impactada (ej. "torso_upper", "foot").
   - timeOffset   : Compensacion de latencia (lag) en milisegundos.

 Requisitos:
   - Requiere IsHumanPlayer(eAttacker) e IsHumanSniperWeapon(sWeapon).
   - Requiere que level.origCallbackPlayerDamage haya sido respaldada antes
     por HookSniperDamage().
===============================================================================
*/
SniperCallback_PlayerDamage(eInflictor, eAttacker, iDamage, iDFlags, sMeansOfDeath, sWeapon, vPoint, vDir, sHitLoc, timeOffset)
{
	// Proteccion de aparicion (PezAI_SpawnProtInit):
    // 1. La victima protegida sigue siendo inmune a cualquier ataque enemigo.
    if(self PezAI_SpawnProtBlocks(sMeansOfDeath))
        return;

    // 2. El atacante protegido tiene bloqueado todo ataque nuevo, excepto granadas previas a morir y Martirio.
    if(isDefined(eAttacker) && isPlayer(eAttacker) && eAttacker != self && eAttacker PezAI_SpawnProtBlocksAttack(eInflictor, sMeansOfDeath, sWeapon))
        return;

    if (IsHumanPlayer(eAttacker) && isDefined(sWeapon) && IsHumanSniperWeapon(sWeapon))
    {
        iDamage = 1000;
    }
    else if (isDefined(eAttacker) && isPlayer(eAttacker) && !IsHumanPlayer(eAttacker) && eAttacker != self)
    {
        // Potenciador de balas SOLO para bots (compensa hipfire segun distancia, alcance y dispersion del arma)
        iDamage = self PezAI_CalcBotBulletDamage(eAttacker, iDamage, sMeansOfDeath, sWeapon);
    }

    if(isDefined(self.bIsBot) && self.bIsBot && isDefined(eAttacker) && isPlayer(eAttacker) && eAttacker != self && self IsEnemy(eAttacker))
    {
        self PezAI_OnDamaged(eAttacker);
    }

    // Inmunidad total (sin empujon ni tiron de mira) para snipers humanos (M40A3 / R700)
    if (IsHumanPlayer(self) && IsHumanSniperWeapon(self getCurrentWeapon()))
    {
        if (isDefined(sMeansOfDeath) && (sMeansOfDeath == "MOD_RIFLE_BULLET" || sMeansOfDeath == "MOD_PISTOL_BULLET" || sMeansOfDeath == "MOD_HEAD_SHOT"))
        {
            if (isDefined(level.iDFLAGS_NO_KNOCKBACK))
                iDFlags = iDFlags | level.iDFLAGS_NO_KNOCKBACK;
            else
                iDFlags = iDFlags | 8;

            inGrace = ((isDefined(level.inPrematchPeriod) && level.inPrematchPeriod) || (isDefined(level.gameEnded) && level.gameEnded));
            isFriendly = (isDefined(level.teamBased) && level.teamBased && isDefined(eAttacker) && isPlayer(eAttacker) && eAttacker != self && isDefined(eAttacker.pers["team"]) && isDefined(self.pers["team"]) && eAttacker.pers["team"] == self.pers["team"]);

            if (!inGrace && !isFriendly)
            {
                // Aproximar modificadores de perks que normalmente aplica origCallbackPlayerDamage
                adjDamage = iDamage;
                if (isDefined(eAttacker) && isPlayer(eAttacker) && eAttacker hasPerk("specialty_bulletdamage"))
                    adjDamage = int(adjDamage * 1.4);
                if (self hasPerk("specialty_armorvest"))
                    adjDamage = int(adjDamage * 0.75);
                if (adjDamage < 1)
                    adjDamage = 1;

                // Si el impacto no es letal, descuenta la vida directo sin activar viewkick en el cliente
                if (self.health > adjDamage)
                {
                    self.health -= adjDamage;
                    return;
                }
            }
        }
    }

    wasAlive = (isDefined(self.sessionstate) && self.sessionstate == "playing" && isAlive(self));
    isKnifeHit = (wasAlive && IsHumanPlayer(self) && isDefined(sMeansOfDeath) && sMeansOfDeath == "MOD_MELEE");

    if (isDefined(level.origCallbackPlayerDamage))
        self [[level.origCallbackPlayerDamage]](eInflictor, eAttacker, iDamage, iDFlags, sMeansOfDeath, sWeapon, vPoint, vDir, sHitLoc, timeOffset);

    if (isKnifeHit && isDefined(self) && (!isAlive(self) || !isDefined(self.sessionstate) || self.sessionstate != "playing" || (isDefined(self.health) && self.health <= 0)))
    {
        self playLocalSound("mp_killstreak_heli");
    }
}

// Calcula el multiplicador de dano para balas disparadas por bots (no afecta granadas, cuchillo ni humanos)
PezAI_CalcBotBulletDamage(bot, baseDamage, sMeansOfDeath, sWeapon)
{
    scale = getdvarFloat("svr_pezbots_botdmg_scale");
    if (scale <= 0.0 || !isDefined(sMeansOfDeath) || !isDefined(sWeapon))
        return baseDamage;

    // Solo aplica a impactos de bala al cuerpo (no amplifica explosivos, cuchillo ni headshots)
    if (sMeansOfDeath != "MOD_RIFLE_BULLET" && sMeansOfDeath != "MOD_PISTOL_BULLET")
        return baseDamage;

    dist = Distance(bot.origin, self.origin);

    // Sin compensacion a quemarropa (< 250u)
    if (dist <= 250.0)
        return baseDamage;

    // 1. Factor de distancia normalizado (crece entre 250u y 1700u)
    distFactor = (dist - 250.0) / 1450.0;
    if (distFactor > 1.0)
        distFactor = 1.0;

    // 2. Factor de alcance efectivo del arma (leido desde PeZBOT_WeaponDefs.csv)
    engageRange = 1500.0;
    if (isDefined(bot.maxEngageRange) && bot.maxEngageRange > 0)
        engageRange = bot.maxEngageRange * 1.0;

    rangeFactor = engageRange / 1500.0;
    if (rangeFactor < 0.65)
        rangeFactor = 0.65;
    if (rangeFactor > 1.35)
        rangeFactor = 1.35;

    // 3. Factor de dispersion de cadera (hipfire) segun clase de arma
    spreadFactor = 1.0;
    if (isSubStr(sWeapon, "saw") || isSubStr(sWeapon, "rpd") || isSubStr(sWeapon, "m60e4"))
        spreadFactor = 1.25; // Ametralladoras ligeras
    else if (IsAnySniperWeapon(sWeapon))
        spreadFactor = 1.20; // Francotiradores sin mira
    else if (isSubStr(sWeapon, "ak47") || isSubStr(sWeapon, "g3") || isSubStr(sWeapon, "m14") || isSubStr(sWeapon, "m4") || isSubStr(sWeapon, "g36c") || isSubStr(sWeapon, "m16"))
        spreadFactor = 1.10; // Fusiles de asalto
    else if (isSubStr(sWeapon, "mp5") || isSubStr(sWeapon, "skorpion") || isSubStr(sWeapon, "uzi") || isSubStr(sWeapon, "ak74u") || isSubStr(sWeapon, "p90"))
        spreadFactor = 0.85; // Subfusiles
    else if (isSubStr(sWeapon, "winchester") || isSubStr(sWeapon, "m1014"))
        spreadFactor = 0.65; // Escopetas

    // Bono base + distancia (sin el doble * 0.45)
    bonusRaw = 0.18 + (distFactor * rangeFactor * spreadFactor * 0.55);

    // Compensacion extra cuando un humano sostiene sniper y los bots pierden specialty_bulletaccuracy
    if (getdvarFloat("perk_weapSpreadMultiplier") < 0.1)
        bonusRaw = bonusRaw + 0.22;

    bonusMult = bonusRaw * scale;
    if (bonusMult > 0.85)
        bonusMult = 0.85;

    finalDamage = int(baseDamage * (1.0 + bonusMult));

    // Limite de seguridad para evitar bajas de 1 bala en armas automaticas
    cap = 55;
    if (IsAnySniperWeapon(sWeapon))
        cap = 85;
    if (cap < baseDamage)
        cap = baseDamage;
    if (finalDamage > cap)
        finalDamage = cap;

    return finalDamage;
}


// 013p: reaccion inmediata del bot al recibir dano (especialmente por la espalda o flanco)
PezAI_OnDamaged(eAttacker)
{
    if(!isDefined(self.sessionstate) || self.sessionstate != "playing")
        return;

    now = gettime();
    self.revivalLastAttacker = eAttacker;
    self.revivalLastAttackerPos = eAttacker.origin;
    self.revivalLastAttackerTime = now;
    self.pezLastHurtTime = now;

    if(!isDefined(level.pezSmart) || !level.pezSmart)
        return;

    toAttacker = (eAttacker.origin[0] - self.origin[0], eAttacker.origin[1] - self.origin[1], 0);
    if(DistanceSquared((0,0,0), toAttacker) <= 1.0)
        return;

    fwd = anglesToForward(self getplayerangles());
    fwd2D = VectorNormalize((fwd[0], fwd[1], 0));
    dir2D = VectorNormalize(toAttacker);
    dot = vectorDot(fwd2D, dir2D);

    self.pezNextScan = 0;

    // Ataque por la espalda o fuera del cono frontal (reaccion humana)
    if(dot < 0.35)
    {
        self.pezShotFromBehindTime = now;
        self.pezSnapTurnUntil = now + 500;
        self.pezAmbushReactUntil = now + 900;
        self.pezAcquireTime = now;
        self.pezReactMs = randomIntRange(260, 420) + int((1.0 - level.pezSkill) * 240.0);
        self.bestTarget = eAttacker;
        self.bFaceNearestEnemy = true;
        self.dodgeTimer = 0;
        if(self.stance == "crouch")
            self.stance = "stand";
    }
}

/*
===============================================================================
 Funcion: IsHumanPlayer(player)
 Proposito:
   Verifica de forma estricta si una entidad corresponde a un jugador humano
   real y no a un bot de PeZBOT.

 Parametros:
   - player : Entidad a evaluar.

 Retorno:
   - true  : Si es un jugador conectado y controlado por un humano.
   - false : Si no esta definido, no es jugador o posee marcas de bot.
===============================================================================
*/
IsHumanPlayer(player)
{
    if (!isDefined(player) || !isPlayer(player))
        return false;

    if (isDefined(player.bIsBot) && player.bIsBot)
        return false;

    if (isDefined(player.pers["isBot"]) && player.pers["isBot"])
        return false;

    return true;
}

/*
===============================================================================
 Funcion: IsHumanSniperWeapon(weapon)
 Proposito:
   Determina si el nombre interno de un arma corresponde a uno de los rifles
   de francotirador "m40a3" o "remington700" de COD4 (incluyendo variantes con mira ACOG).

 Parametros:
   - weapon : String con el nombre interno del arma (ej. "m40a3_mp",
              "remington700_acog_mp").

 Retorno:
   - true  : Si el arma es un francotirador valido "m40a3" o "remington700".
   - false : Si el parametro no esta definido, es "none" u otra arma.

 Nota:
   Usa isSubStr() para detectar coincidencias parciales, cubriendo asi tanto
   la mira estandar (_mp) como la mira ACOG (_acog_mp) sin duplicar codigo.
===============================================================================
*/
IsHumanSniperWeapon(weapon)
{
    if (!isDefined(weapon) || weapon == "none")
        return false;

    if (isSubStr(weapon, "m40a3") || isSubStr(weapon, "remington700"))
        return true;

    return false;
}

/*
===============================================================================
 Funcion: IsAnySniperWeapon(weapon)
 Proposito:
   Determina si un arma corresponde a cualquier rifle de francotirador de CoD4
   (M40A3, R700, Barrett, Dragunov o M21). Usado por los bots en
   PezAI_CalcBotBulletDamage() para conservar su compensacion de hipfire.
===============================================================================
*/
IsAnySniperWeapon(weapon)
{
    if (IsHumanSniperWeapon(weapon))
        return true;

    if (isDefined(weapon) && (isSubStr(weapon, "barrett") || isSubStr(weapon, "dragunov") || isSubStr(weapon, "m21")))
        return true;

    return false;
}

/*
===============================================================================
 Funcion: HasHumanSniperInInventory(player)
 Proposito:
   Comprueba si el jugador humano eligio y porta un rifle M40A3 o Remington 700
   dentro de su lista de armas primarias.

 Parametros:
   - player : Entidad del jugador humano a inspeccionar.

 Retorno:
   - true  : Si al menos una de sus armas primarias es un rifle sniper M40A3 o Remington 700.
   - false : Si no posee rifles de francotirador M40A3 o Remington 700 en su equipamiento.
===============================================================================
*/
HasHumanSniperInInventory(player)
{
    if (!IsHumanPlayer(player))
        return false;

    weapons = player getWeaponsListPrimaries();
    if (!isDefined(weapons))
        return false;

    for (i = 0; i < weapons.size; i++)
    {
        if (IsHumanSniperWeapon(weapons[i]))
            return true;
    }

    return false;
}

/*
===============================================================================
 Funcion: MonitorHumanSnipers()
 Proposito:
   Supervisa en cada frame de servidor (0.05s) a todos los jugadores para
   aplicar las ventajas de francotirador exclusivamente a jugadores humanos
   que eligieron sniper M40A3 o Remington 700 y lo tienen activo en la mano.

 Funcionamiento:
   1. En bots: asegura que nunca posean specialty_bulletaccuracy ni
      specialty_fastreload, evitando que hereden los DVARs globales.
   2. En humanos con sniper en su equipamiento: otorga velocidad de movimiento
      (1.4) y resistencia de sprint (specialty_longersprint).
   3. En humanos sosteniendo el sniper en la mano: activa los perks de
      precision (specialty_bulletaccuracy -> perk_weapSpreadMultiplier 0.001)
      y recarga rapida (specialty_fastreload -> perk_weapReloadMultiplier 0.35),
      junto con penetracion y contener respiracion.
   4. Al cambiar a pistola, granada o cualquier otra arma: retira de inmediato
      specialty_bulletaccuracy y specialty_fastreload para que ninguna otra
      arma ni otro jugador aproveche los multiplicadores de sniper.

 Uso:
   Se ejecuta como hilo continuo desde init().
===============================================================================
*/
MonitorHumanSnipers()
{
    sniperDvarsActive = false;

    while (1)
    {
        anyHumanHoldingSniper = false;

        if (isDefined(level.players))
        {
            // Primera pasada: evaluar estado de cada humano y detectar si alguno empuna sniper
            for (i = 0; i < level.players.size; i++)
            {
                player = level.players[i];
                if (!isDefined(player) || !IsHumanPlayer(player))
                    continue;

                if (!isDefined(player.sessionstate) || player.sessionstate != "playing")
                {
                    player.sniperHasEquipped = false;
                    player.sniperIsHolding = false;
                    continue;
                }

                hasSniperEquipped = HasHumanSniperInInventory(player);
                player.sniperHasEquipped = hasSniperEquipped;
                player.sniperIsHolding = (hasSniperEquipped && IsHumanSniperWeapon(player getCurrentWeapon()));

                if (player.sniperIsHolding)
                    anyHumanHoldingSniper = true;
            }

            // Actualizar DVARs globales solo en cambios de estado, limpiando antes a bots y no-snipers
            if (anyHumanHoldingSniper && !sniperDvarsActive)
            {
                for (i = 0; i < level.players.size; i++)
                {
                    p = level.players[i];
                    if (!isDefined(p))
                        continue;

                    if (!IsHumanPlayer(p))
                    {
                        if (p hasPerk("specialty_bulletaccuracy"))
                            p unsetPerk("specialty_bulletaccuracy");
                    }
                    else if (isDefined(p.sessionstate) && p.sessionstate == "playing" && (!isDefined(p.sniperIsHolding) || !p.sniperIsHolding))
                    {
                        p DisableSniperHandPerks(true);
                    }
                }
                setDvar("perk_weapSpreadMultiplier", "0.001");
                setDvar("perk_weapReloadMultiplier", "0.35");
                sniperDvarsActive = true;
            }
            else if (!anyHumanHoldingSniper && sniperDvarsActive)
            {
                setDvar("perk_weapSpreadMultiplier", "0.65");
                setDvar("perk_weapReloadMultiplier", "0.5");
                sniperDvarsActive = false;
            }

            // Segunda pasada: aplicar perks, movilidad y dvars de cliente
            for (i = 0; i < level.players.size; i++)
            {
                player = level.players[i];
                if (!isDefined(player))
                    continue;

                // Los bots nunca usan recarga rapida de sniper, y solo usan bulletaccuracy cuando el DVAR de sniper (0.001) no esta activo
                if (!IsHumanPlayer(player))
                {
                    if (player hasPerk("specialty_fastreload"))
                        player unsetPerk("specialty_fastreload");

                    if (sniperDvarsActive || !isDefined(level.pezSkill) || level.pezSkill < 0.5)
                    {
                        if (player hasPerk("specialty_bulletaccuracy"))
                            player unsetPerk("specialty_bulletaccuracy");
                    }
                    else if (isDefined(player.sessionstate) && player.sessionstate == "playing")
                    {
                        if (!player hasPerk("specialty_bulletaccuracy"))
                            player setPerk("specialty_bulletaccuracy");
                    }
                    continue;
                }

                // Si el humano murio o esta en espectador, limpiar estado y restaurar valores base
                if (!isDefined(player.sessionstate) || player.sessionstate != "playing")
                {
                    player SetHumanSniperSpeed(false);
                    player ClearTempSniperPerks();
                    player DisableSniperHandPerks(false);
                    player SetHumanSniperClientDvars(false);
                    continue;
                }

                // 1. MOVILIDAD: aplica mientras el humano lleve elegido el sniper en su clase
                if (player.sniperHasEquipped)
                {
                    player SetHumanSniperSpeed(true);
                    player ApplyTempSniperPerk("specialty_longersprint");
                }
                else
                {
                    player SetHumanSniperSpeed(false);
                    player RemoveSingleTempSniperPerk("specialty_longersprint");
                }

                // 2. PRECISION Y RECARGA DE SNIPER: aplica SOLO con el rifle sniper en la mano
                if (player.sniperIsHolding)
                {
                    player ApplyTempSniperPerk("specialty_bulletpenetration");
                    player ApplyTempSniperPerk("specialty_holdbreath");
                    player EnableSniperHandPerks();
                    player SetHumanSniperClientDvars(true);
                }
                else
                {
                    player RemoveSingleTempSniperPerk("specialty_bulletpenetration");
                    player RemoveSingleTempSniperPerk("specialty_holdbreath");
                    player SetHumanSniperClientDvars(false);

                    if (sniperDvarsActive)
                    {
                        // Hay otro humano con sniper: suspender tambien perks nativos conflictivos
                        player DisableSniperHandPerks(true);
                    }
                    else
                    {
                        // Nadie empuna sniper: quitar solo perks temporales y conservar/restaurar los nativos
                        player RemoveSingleTempSniperPerk("specialty_bulletaccuracy");
                        player RemoveSingleTempSniperPerk("specialty_fastreload");
                        player.sniperHandPerksActive = false;
                        player RestoreSuspendedNativeSniperPerks();
                    }
                }
            }
        }

        wait 0.05;
    }
}

SetHumanSniperSpeed(enable)
{
    if (!isDefined(self.sniperSpeedApplied))
        self.sniperSpeedApplied = false;

    if (enable && !self.sniperSpeedApplied)
    {
        self setMoveSpeedScale(1.4);
        self.sniperSpeedApplied = true;
    }
    else if (!enable && self.sniperSpeedApplied)
    {
        self setMoveSpeedScale(1.0);
        self.sniperSpeedApplied = false;
    }
}

/*
===============================================================================
 Funcion: EnableSniperHandPerks()
 Proposito:
   Activa en el jugador humano (self) los perks vinculados directamente a
   perk_weapSpreadMultiplier y perk_weapReloadMultiplier mientras sostiene
   su rifle sniper en la mano.

 Funcionamiento:
   Registra si el jugador ya poseia specialty_bulletaccuracy o
   specialty_fastreload de forma nativa en su clase para poder suspenderlos
   cuando cambie a pistola u otra arma, evitando que hereden los valores
   modificados de sniper.
===============================================================================
*/
EnableSniperHandPerks()
{
    if (!isDefined(self.nativeSniperConflictPerks))
        self.nativeSniperConflictPerks = [];

    if (!isDefined(self.sniperHandPerksActive))
        self.sniperHandPerksActive = false;

    if (!self.sniperHandPerksActive)
    {
        if (self hasPerk("specialty_bulletaccuracy") && (!isDefined(self.tempSniperPerks) || !isDefined(self.tempSniperPerks["specialty_bulletaccuracy"])))
            self.nativeSniperConflictPerks["specialty_bulletaccuracy"] = true;

        if (self hasPerk("specialty_fastreload") && (!isDefined(self.tempSniperPerks) || !isDefined(self.tempSniperPerks["specialty_fastreload"])))
            self.nativeSniperConflictPerks["specialty_fastreload"] = true;
    }

    self ApplyTempSniperPerk("specialty_bulletaccuracy");
    self ApplyTempSniperPerk("specialty_fastreload");
    self.sniperHandPerksActive = true;
}

/*
===============================================================================
 Funcion: DisableSniperHandPerks(suspendNative)
 Proposito:
   Retira specialty_bulletaccuracy y specialty_fastreload cuando el jugador
   humano guarda el rifle sniper o empuna cualquier otra arma.

 Parametros:
   - suspendNative : Booleano. Si es true, suspende tambien los perks nativos
                     de clase mientras no tenga el sniper en la mano para que
                     su pistola o secundaria no reciba spread 0.001 ni recarga
                     0.35. Si es false (al morir), limpia el registro.
===============================================================================
*/
DisableSniperHandPerks(suspendNative)
{
    self RemoveSingleTempSniperPerk("specialty_bulletaccuracy");
    self RemoveSingleTempSniperPerk("specialty_fastreload");
    self.sniperHandPerksActive = false;

    if (suspendNative)
    {
        if (self hasPerk("specialty_bulletaccuracy"))
        {
            if (!isDefined(self.nativeSniperConflictPerks))
                self.nativeSniperConflictPerks = [];
            self.nativeSniperConflictPerks["specialty_bulletaccuracy"] = true;
            self unsetPerk("specialty_bulletaccuracy");
        }

        if (self hasPerk("specialty_fastreload"))
        {
            if (!isDefined(self.nativeSniperConflictPerks))
                self.nativeSniperConflictPerks = [];
            self.nativeSniperConflictPerks["specialty_fastreload"] = true;
            self unsetPerk("specialty_fastreload");
        }
    }
    else
    {
        self.nativeSniperConflictPerks = undefined;
    }
}

/*
===============================================================================
 Funcion: RestoreSuspendedNativeSniperPerks()
 Proposito:
   Devuelve al jugador humano (self) sus perks nativos specialty_bulletaccuracy
   o specialty_fastreload una vez que ningun humano esta empuando sniper y
   los DVARs globales han vuelto a sus valores por defecto (0.65 y 0.5).
===============================================================================
*/
RestoreSuspendedNativeSniperPerks()
{
    if (!isDefined(self.nativeSniperConflictPerks))
        return;

    if (isDefined(self.nativeSniperConflictPerks["specialty_bulletaccuracy"]) && self.nativeSniperConflictPerks["specialty_bulletaccuracy"])
    {
        if (!self hasPerk("specialty_bulletaccuracy"))
            self setPerk("specialty_bulletaccuracy");
        self.nativeSniperConflictPerks["specialty_bulletaccuracy"] = undefined;
    }

    if (isDefined(self.nativeSniperConflictPerks["specialty_fastreload"]) && self.nativeSniperConflictPerks["specialty_fastreload"])
    {
        if (!self hasPerk("specialty_fastreload"))
            self setPerk("specialty_fastreload");
        self.nativeSniperConflictPerks["specialty_fastreload"] = undefined;
    }
}

/*
===============================================================================
 Funcion: SetHumanSniperClientDvars(enable)
 Proposito:
   Sincroniza localmente en el cliente del jugador humano (self) los valores
   de dispersion y velocidad de recarga para que la cruceta y la animacion
   coincidan exactamente con el servidor sin saturar comandos de red.

 Parametros:
   - enable : true para aplicar valores de sniper (0.001 / 0.35);
              false para restaurar valores normales (0.65 / 0.5).
===============================================================================
*/
SetHumanSniperClientDvars(enable)
{
    if (!IsHumanPlayer(self))
        return;

    if (!isDefined(self.sniperClientDvarActive))
        self.sniperClientDvarActive = false;

    if (enable && !self.sniperClientDvarActive)
    {
        self setClientDvar("perk_weapSpreadMultiplier", "0.001");
        self setClientDvar("perk_weapReloadMultiplier", "0.35");
        self setClientDvar("bg_viewKickScale", "0");
        self.sniperClientDvarActive = true;
    }
    else if (!enable && self.sniperClientDvarActive)
    {
        self setClientDvar("perk_weapSpreadMultiplier", "0.65");
        self setClientDvar("perk_weapReloadMultiplier", "0.5");
        self setClientDvar("bg_viewKickScale", "0.8");
        self.sniperClientDvarActive = false;
    }
}

/*
===============================================================================
 Funcion: ApplyTempSniperPerk(perk)
 Proposito:
   Asigna de forma segura un perk temporal al jugador (self) y lo registra
   en self.tempSniperPerks para su posterior limpieza controlada.

 Parametros:
   - perk : Nombre interno del perk en CoD4 (ej. "specialty_bulletaccuracy").
===============================================================================
*/
ApplyTempSniperPerk(perk)
{
    if (!isDefined(self.tempSniperPerks))
        self.tempSniperPerks = [];

    if (!self hasPerk(perk))
    {
        self setPerk(perk);
        self.tempSniperPerks[perk] = true;
    }
}

/*
===============================================================================
 Funcion: RemoveSingleTempSniperPerk(perk)
 Proposito:
   Retira un perk temporal especifico previamente otorgado por
   ApplyTempSniperPerk() al jugador (self).

 Parametros:
   - perk : Nombre interno del perk a remover.
===============================================================================
*/
RemoveSingleTempSniperPerk(perk)
{
    if (!isDefined(self.tempSniperPerks))
        return;

    if (isDefined(self.tempSniperPerks[perk]) && self.tempSniperPerks[perk])
    {
        self unsetPerk(perk);
        self.tempSniperPerks[perk] = undefined;
    }
}

/*
===============================================================================
 Funcion: ClearTempSniperPerks()
 Proposito:
   Elimina todos los perks temporales de francotirador activos en el jugador
   (self), utilizado al morir, cambiar de equipo o salir de partida.
===============================================================================
*/
ClearTempSniperPerks()
{
    if (!isDefined(self.tempSniperPerks))
        return;

    keys = getArrayKeys(self.tempSniperPerks);
    for (i = 0; i < keys.size; i++)
    {
        perk = keys[i];
        if (isDefined(self.tempSniperPerks[perk]) && self.tempSniperPerks[perk])
        {
            self unsetPerk(perk);
            self.tempSniperPerks[perk] = undefined;
        }
    }
}

DisableHelicopterHardpoint()
{
    while (!isDefined(level.hardpointItems))
        wait 0.05;

    wait 0.05;

    // 1. Anular helicopter_mp en la tabla de rachas (debe ser undefined, no 0)
    level.hardpointItems["helicopter_mp"] = undefined;

    // 2. Desactivar el tweakable real en level.rules
    if (isDefined(level.rules) && isDefined(level.rules["hardpoint"]) && isDefined(level.rules["hardpoint"]["allowhelicopter"]))
        level.rules["hardpoint"]["allowhelicopter"].value = 0;

    setDvar("scr_hardpoint_allowhelicopter", 0);

    // 3. Vigilancia continua para humanos y bots (por si el _hardpoints.gsc del mod ignora el dvar)
    while (1)
    {
        if (isDefined(level.players))
        {
            for (i = 0; i < level.players.size; i++)
            {
                player = level.players[i];
                if (!isDefined(player))
                    continue;

                if (isDefined(player.pers["hardPointItem"]) && player.pers["hardPointItem"] == "helicopter_mp")
                {
                    player.pers["hardPointItem"] = undefined;
                }

                if (isDefined(player.sessionstate) && player.sessionstate == "playing" && player hasWeapon("helicopter_mp"))
                {
                    player takeWeapon("helicopter_mp");

                    if (player getCurrentWeapon() == "helicopter_mp")
                    {
                        primaries = player getWeaponsListPrimaries();
                        if (isDefined(primaries) && primaries.size > 0)
                            player switchToWeapon(primaries[0]);
                    }
                }
            }
        }

        // Respaldo final: si un helicoptero llegara a aparecer, eliminarlo al instante
        if (isDefined(level.chopper))
        {
            level.chopper notify("death");
            level.chopper delete();
            level.chopper = undefined;
        }

        wait 0.1;
    }
}

/*
===============================================================================
 PROTECCION DE APARICION (spawn protection)

 Proposito:
   El CoD4 1.7 base no trae invulnerabilidad al reaparecer: solo elige el punto
   de aparicion con una heuristica (_spawnlogic) que no garantiza nada, y con
   bots moviendose por todo el mapa puede igualmente caer frente a enemigos.
   Aqui, cada vez que un jugador (humano o bot) reaparece, recibe unos segundos
   en los que no recibe dano para que le de tiempo a reaccionar y arrancar.

 Reglas:
   - Dura svr_pezbots_spawnprotect segundos (0 = desactivada). Se puede cambiar
     en caliente: PezAI_ConfigWatcher refresca los dvars cada segundo.
   - svr_pezbots_spawnprotect_bots 0 deja la proteccion solo para humanos.
   - No se aplica a la primera aparicion de la ronda (prematch): ahi todos
     estan congelados en sus zonas de inicio.
   - Se pierde antes de tiempo si el protegido hace dano a otro jugador.
   - El suicidio (MOD_SUICIDE) y las zonas de muerte del mapa (MOD_TRIGGER_HURT)
     siguen matando: BotSuicide() usa Suicide() cuando un bot se sale del mapa.
   - El bloqueo del dano se hace en SniperCallback_PlayerDamage (el hook de
     dano que ya existia), asi que tambien cubre el cuchillo de los bots.
===============================================================================
*/
PezAI_SpawnProtInit()
{
    // jugadores que ya estaban conectados cuando arranco el script
    players = getentarray("player", "classname");
    for(i = 0; i < players.size; i++)
        players[i] thread PezAI_SpawnProtWatch();

    // jugadores que se conecten despues (los bots tambien disparan "connected")
    for(;;)
    {
        level waittill("connected", player);
        player thread PezAI_SpawnProtWatch();
    }
}

// Un vigilante por jugador: avisa en cada reaparicion ("spawned_player").
PezAI_SpawnProtWatch()
{
    self endon("disconnect");

    // evita duplicar el vigilante si el jugador se detecta por las dos vias
    if(isDefined(self.pezSpawnProtWatching))
        return;
    self.pezSpawnProtWatching = true;

    if(IsHumanPlayer(self))
        self thread PezAI_SpawnProtWatchGrenades();

    for(;;)
    {
        self waittill("spawned_player");
        self PezAI_SpawnProtOnSpawn();
    }
}

// Etiqueta cada granada lanzada por un humano indicando si salio antes de morir o durante spawn protection.
PezAI_SpawnProtWatchGrenades()
{
    self endon("disconnect");

    for(;;)
    {
        self waittill("grenade_fire", grenade, weaponName);
        if(!isDefined(grenade))
            continue;

        if(self PezAI_IsSpawnProtected())
        {
            grenade.pezThrownInSpawnProt = true;
        }
        else if(isDefined(self.sessionstate) && self.sessionstate == "playing")
        {
            grenade.pezPreDeathThrow = true;
            if(isDefined(self.pezSpawnSeq))
                grenade.pezThrowSpawnSeq = self.pezSpawnSeq;
            else
                grenade.pezThrowSpawnSeq = 0;
        }
    }
}

// Se llama justo al reaparecer: fija hasta cuando dura la proteccion.
PezAI_SpawnProtOnSpawn()
{
    if(!isDefined(self.pezSpawnSeq))
        self.pezSpawnSeq = 0;
    self.pezSpawnSeq++;

    if(IsHumanPlayer(self))
        self.sniperSpeedApplied = false;
    else if(isDefined(self.bIsBot) && self.bIsBot)
        self.pezWasDown = true;

    self.pezSpawnProtUntil = 0;

    if(!isDefined(level.pezSpawnProtMs) || level.pezSpawnProtMs <= 0)
    {
        self notify("pez_spawnprot_grenades_end");
        self.pezSpawnProtWeaponsBlocked = false;
        return;
    }

    // primera aparicion de la ronda: todos estan congelados en el prematch
    if(isDefined(level.inPrematchPeriod) && level.inPrematchPeriod)
    {
        self notify("pez_spawnprot_grenades_end");
        self.pezSpawnProtWeaponsBlocked = false;
        return;
    }

    // bots opcionales (svr_pezbots_spawnprotect_bots 0 = solo humanos)
    if(!IsHumanPlayer(self) && isDefined(level.pezSpawnProtBots) && !level.pezSpawnProtBots)
    {
        self notify("pez_spawnprot_grenades_end");
        self.pezSpawnProtWeaponsBlocked = false;
        return;
    }

    self.pezSpawnProtUntil = gettime() + level.pezSpawnProtMs;
    self thread PezAI_SpawnProtBlink();
    if(IsHumanPlayer(self))
    {
        self.pezSpawnProtWeaponsBlocked = true;
        self thread PezAI_SpawnProtHud();
        self thread PezAI_SpawnProtBlockGrenades();
    }
}

// Muestra un contador regresivo en el HUD del jugador humano mientras dura su proteccion.
PezAI_SpawnProtHud()
{
    self endon("disconnect");
    self notify("pez_spawnprot_hud_end");
    self endon("pez_spawnprot_hud_end");

    if(isDefined(self.pezSpawnProtHudTimer))
    {
        self.pezSpawnProtHudTimer destroy();
        self.pezSpawnProtHudTimer = undefined;
    }

    wait 0.05;

    if(!isDefined(self.pezSpawnProtUntil) || gettime() >= self.pezSpawnProtUntil || !isDefined(self.sessionstate) || self.sessionstate != "playing" || !isAlive(self))
        return;

    remaining = (self.pezSpawnProtUntil - gettime()) / 1000.0;
    if(remaining <= 0.0)
        return;

    timerHud = newClientHudElem(self);
    timerHud.horzAlign = "center";
    timerHud.vertAlign = "middle";
    timerHud.alignX = "center";
    timerHud.alignY = "middle";
    timerHud.x = 0;
    timerHud.y = 0;
    timerHud.font = "objective";
    timerHud.fontScale = 1.5;
    timerHud.color = (1.0, 0.85, 0.2);
    timerHud.alpha = 0.95;
    timerHud.hideWhenInMenu = true;

    // Concatena tu mensaje personalizado justo antes de los numeros
    timerHud.label = level.pezSpawnProtLabel;
    timerHud setTenthsTimer(remaining);

    self.pezSpawnProtHudTimer = timerHud;

    lastTick = -1;
    while(isDefined(self.pezSpawnProtUntil) && gettime() < self.pezSpawnProtUntil && isDefined(self.sessionstate) && self.sessionstate == "playing" && isAlive(self))
    {
        sec = int(((self.pezSpawnProtUntil - gettime()) + 999) / 1000.0);
        if(sec != lastTick && sec > 0)
        {
            lastTick = sec;
            self playLocalSound("MP_hit_alert");
        }
        wait 0.1;
    }

    if(isDefined(timerHud))
        timerHud destroy();

    if(isDefined(self) && isPlayer(self))
        self.pezSpawnProtHudTimer = undefined;
}

// Hace parpadear al jugador/bot mientras dura la proteccion de aparicion.
PezAI_SpawnProtBlink()
{
    self endon("disconnect");
    self notify("pez_spawnprot_blink_end");
    self endon("pez_spawnprot_blink_end");

    self show();
    wait 0.05;

    while(isDefined(self.pezSpawnProtUntil) && gettime() < self.pezSpawnProtUntil && isDefined(self.sessionstate) && self.sessionstate == "playing" && isAlive(self))
    {
        self hide();
        wait 0.1;

        if(!isDefined(self) || !isPlayer(self))
            return;

        self show();

        if(!isDefined(self.pezSpawnProtUntil) || gettime() >= self.pezSpawnProtUntil || !isDefined(self.sessionstate) || self.sessionstate != "playing" || !isAlive(self))
            break;

        wait 0.1;
    }

    if(isDefined(self) && isPlayer(self))
        self show();
}

// true si el jugador o bot tiene proteccion de aparicion activa en este momento.
PezAI_IsSpawnProtected()
{
    if(!isDefined(self.pezSpawnProtUntil) || self.pezSpawnProtUntil <= 0)
        return false;

    if(gettime() >= self.pezSpawnProtUntil)
    {
        self.pezSpawnProtUntil = 0;
        return false;
    }

    return true;
}

// Bloquea el disparo de todas las armas (incluyendo RPG-7, granadas, lanzagranadas y explosivos) excepto la bomba de humo (smoke_grenade_mp),
// poniendo su municion a 0 sin usar disableWeapons(), para que el arma siga visible y lista sin animacion al terminar la proteccion.
PezAI_SpawnProtBlockGrenades()
{
    self endon("disconnect");
    self notify("pez_spawnprot_grenades_end");
    self endon("pez_spawnprot_grenades_end");

    if(!IsHumanPlayer(self))
        return;

    self.pezSpawnProtWeaponsBlocked = true;

    if(!isDefined(self.sessionstate) || self.sessionstate != "playing" || !isAlive(self))
        wait 0.05;

    if(!isDefined(self.pezSpawnProtUntil) || gettime() >= self.pezSpawnProtUntil || !isDefined(self.sessionstate) || self.sessionstate != "playing" || !isAlive(self))
    {
        self.pezSpawnProtWeaponsBlocked = false;
        return;
    }

    savedWeapons = [];
    savedClip = [];
    savedStock = [];

    while(isDefined(self.pezSpawnProtUntil) && gettime() < self.pezSpawnProtUntil && isDefined(self.sessionstate) && self.sessionstate == "playing" && isAlive(self))
    {
        weapons = self getWeaponsList();
        if(isDefined(weapons))
        {
            for(i = 0; i < weapons.size; i++)
            {
                w = weapons[i];
                if(!isDefined(w) || w == "" || w == "none" || w == "smoke_grenade_mp" || w == "radar_mp" || w == "airstrike_mp" || w == "helicopter_mp" || w == "briefcase_bomb_mp" || w == "briefcase_bomb_defuse_mp")
                    continue;

                clip = self getWeaponAmmoClip(w);
                stock = self getWeaponAmmoStock(w);

                if(clip > 0 || stock > 0)
                {
                    idx = -1;
                    for(j = 0; j < savedWeapons.size; j++)
                    {
                        if(savedWeapons[j] == w)
                        {
                            idx = j;
                            break;
                        }
                    }

                    if(idx == -1)
                    {
                        idx = savedWeapons.size;
                        savedWeapons[idx] = w;
                        savedClip[idx] = clip;
                        savedStock[idx] = stock;
                    }
                    else
                    {
                        savedClip[idx] += clip;
                        savedStock[idx] += stock;

                        if(!isSubStr(w, "grenade_mp"))
                        {
                            maxClip = weaponClipSize(w);
                            if(isDefined(maxClip) && maxClip > 0 && savedClip[idx] > maxClip)
                            {
                                savedStock[idx] += (savedClip[idx] - maxClip);
                                savedClip[idx] = maxClip;
                            }
                        }
                    }

                    self setWeaponAmmoClip(w, 0);
                    self setWeaponAmmoStock(w, 0);
                }
            }
        }

        wait 0.05;
    }

    if(isDefined(self) && isPlayer(self))
    {
        if(isDefined(self.sessionstate) && self.sessionstate == "playing" && isAlive(self))
        {
            for(i = 0; i < savedWeapons.size; i++)
            {
                w = savedWeapons[i];
                if(self hasWeapon(w))
                {
                    self setWeaponAmmoClip(w, savedClip[i]);
                    self setWeaponAmmoStock(w, savedStock[i]);
                }
            }
        }

        self.pezSpawnProtWeaponsBlocked = false;
    }
}

// true si self (la victima) esta protegido frente a este tipo de dano.
PezAI_SpawnProtBlocks(sMeansOfDeath)
{
    if(!self PezAI_IsSpawnProtected())
        return false;

    // el suicidio y las zonas de muerte del mapa siempre deben matar
    if(isDefined(sMeansOfDeath) && (sMeansOfDeath == "MOD_SUICIDE" || sMeansOfDeath == "MOD_TRIGGER_HURT"))
        return false;

    return true;
}

// true si self (el atacante) tiene bloqueado este dano por estar en spawn protection.
// Permite granadas lanzadas en una vida anterior y el perk Martirio (frag_grenade_short_mp),
// manteniendo bloqueados disparos, cuchillo, humo lanzado en spawn protection y cualquier ataque nuevo.
PezAI_SpawnProtBlocksAttack(eInflictor, sMeansOfDeath, sWeapon)
{
    if(!self PezAI_IsSpawnProtected())
        return false;

    if(isDefined(sMeansOfDeath) && (sMeansOfDeath == "MOD_SUICIDE" || sMeansOfDeath == "MOD_TRIGGER_HURT"))
        return false;

    if(isDefined(sMeansOfDeath) && (sMeansOfDeath == "MOD_GRENADE_SPLASH" || sMeansOfDeath == "MOD_GRENADE"))
    {
        // El humo si puede lanzarse durante spawn protection; bloquear su dano por impacto directo.
        if(isDefined(sWeapon) && sWeapon == "smoke_grenade_mp")
            return true;

        // Cualquier granada lanzada mientras ya estaba protegido queda bloqueada.
        if(isDefined(eInflictor) && isDefined(eInflictor.pezThrownInSpawnProt) && eInflictor.pezThrownInSpawnProt)
            return true;

        // 1. Granadas lanzadas antes de morir (frag, flash, stun) en una vida anterior.
        if(isDefined(eInflictor) && isDefined(eInflictor.pezPreDeathThrow) && eInflictor.pezPreDeathThrow)
        {
            if(!isDefined(eInflictor.pezThrowSpawnSeq) || !isDefined(self.pezSpawnSeq) || eInflictor.pezThrowSpawnSeq < self.pezSpawnSeq)
                return false;
        }

        // 2. Perk Martirio o granada cocinada soltada al morir (el motor usa MagicGrenadeType con frag_grenade_short_mp
        //    sin disparar grenade_fire; durante spawn protection las frag tienen municion 0).
        if(isDefined(sWeapon) && (sWeapon == "frag_grenade_mp" || sWeapon == "frag_grenade_short_mp"))
            return false;
    }

    return true;
}

InitHumanExtraRpgAmmo()
{
    players = getentarray("player", "classname");
    for (i = 0; i < players.size; i++)
        players[i] thread WatchHumanExtraRpgAmmo();

    for (;;)
    {
        level waittill("connected", player);
        player thread WatchHumanExtraRpgAmmo();
    }
}

WatchHumanExtraRpgAmmo()
{
    self endon("disconnect");

    if (isDefined(self.humanRpgWatcherActive))
        return;
    self.humanRpgWatcherActive = true;

    for (;;)
    {
        self waittill("spawned_player");
        self thread ApplyHumanExtraRpgAmmo();
    }
}

ApplyHumanExtraRpgAmmo()
{
    self endon("disconnect");
    self endon("spawned_player");
    self endon("death");

    if (!IsHumanPlayer(self))
        return;

    wait 0.05;

    if (!isDefined(self.sessionstate) || self.sessionstate != "playing" || !isAlive(self))
        return;

    if (!self hasWeapon("rpg_mp"))
    {
        while (isDefined(level.inGracePeriod) && level.inGracePeriod && isDefined(self.sessionstate) && self.sessionstate == "playing" && isAlive(self))
        {
            if (self hasWeapon("rpg_mp"))
                break;
            wait 0.1;
        }
    }

    if (!self hasWeapon("rpg_mp"))
        return;

    // Espera a que termine la proteccion de aparicion y se restaure la municion antes de dar cohetes extra.
    while ((self PezAI_IsSpawnProtected() || (isDefined(self.pezSpawnProtWeaponsBlocked) && self.pezSpawnProtWeaponsBlocked)) && isDefined(self.sessionstate) && self.sessionstate == "playing" && isAlive(self))
    {
        wait 0.05;
    }

    if (!isDefined(self.sessionstate) || self.sessionstate != "playing" || !isAlive(self) || !self hasWeapon("rpg_mp"))
        return;

    //en total se desean 4 cohetes y esto lo cumple
    self setWeaponAmmoClip("rpg_mp", 1);
    self setWeaponAmmoStock("rpg_mp", 2);
    extraRockets = 1;

    while (extraRockets > 0 && isDefined(self.sessionstate) && self.sessionstate == "playing" && isAlive(self) && self hasWeapon("rpg_mp"))
    {
        stock = self getWeaponAmmoStock("rpg_mp");
        if (stock < 2)
        {
            self setWeaponAmmoStock("rpg_mp", stock + 1);
            extraRockets--;
        }
        wait 0.1;
    }
}

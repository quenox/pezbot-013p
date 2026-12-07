//////////////////////////////////////////////////////////////////////////////////////////
// PeZBOT 013p - IA mejorada + optimizacion de CPU (sobre 012p / Revival)
//
// Cambios principales (todo lo nuevo esta en funciones PezAI_*):
//  * IA: objetivo por amenaza (prefiere al enemigo que realmente ve o que le dispara),
//        tiempo de reaccion humano, giro/apuntado progresivo con anticipacion, dispersion
//        segun distancia y primeros 0.8s de contacto, sin "vision a traves de paredes"
//        (apunta al ultimo punto visto), memoria corta, avisos al equipo, busqueda de
//        enemigos con incertidumbre y radio de conocimiento, retirada para curarse,
//        reparto de bots entre banderas en dominacion y reinicio del estado al reaparecer.
//  * CPU: dvars en cache, lista compartida de jugadores, cache de vision, rejilla espacial
//        para GetNearestStaticWaypoint, A* sin structs y con reutilizacion de la ruta en los
//        nodos de pasillo, SetAnim/ShootWeapon sin llamadas nativas redundantes,
//        separacion/ClampToGround/humo/trafico con menos trabajo, hilos de bots muertos
//        en reposo y trabajo pesado escalonado en el tiempo.
//  * Las ventajas de los francotiradores humanos NO se han quitado: las 13 funciones del bloque
//        de snipers (HookSniperDamage, SniperCallback_PlayerDamage, MonitorHumanSnipers...)
//        son identicas byte a byte, y la regla de "obviedad" de IsBeingObvious (un objetivo
//        quieto a mas de 1600 unidades no es visto) da exactamente el mismo resultado:
//        solo se comparan distancias al cuadrado.
//
// Nuevos dvars:
//   svr_pezbots_smart     1     IA mejorada (0 = comportamiento 012p + optimizaciones)
//   svr_pezbots_awareness 2000  radio de conocimiento en TDM/FFA (0 = sin limite, como 012p)
//   svr_pezbots_retreat   1     los bots heridos se esconden a curarse (0 = desactivado)
//   svr_pezbots_spawnprotect      3  segundos de proteccion al reaparecer (0 = desactivada)
//   svr_pezbots_spawnprotect_bots 1  los bots tambien la reciben (0 = solo jugadores humanos)
//
// Detector de campers by KenoLiebre (solo humanos SIN francotirador; ver PezCamp_Init):
//   svr_pezbots_camp          1    1 = activo, 0 = desactivado
//   svr_pezbots_camp_time     20   segundos en la misma zona antes del aviso troll
//   svr_pezbots_camp_warn     10   segundos que tiene para moverse antes de quitarle todas las armas
//   svr_pezbots_camp_radius   300  radio (unidades) de la "misma zona"
//   svr_pezbots_camp_gametypes     vacio = todos los modos; o una lista, ej: "war dm"
//
// La dificultad sigue controlandose con svr_pezbots_skill (0.0 - 1.0): ahora tambien
// afecta al tiempo de reaccion, la velocidad de giro, la anticipacion y la dispersion.
//
// Uso del helicoptero desactivado tanto para humanos como para bots.
//
//////////////////////////////////////////////////////////////////////////////////////////
/////////////////////////////////////////////////////////////
// PeZBOT, version: 012p
// Author: s/Hylton
//
// Based on PeZBOT 011p
// Original Author: PEZZALUCIFER
// Original Team: Lord_Gannondorf
/////////////////////////////////////////////////////////////

init()
{
	if (getdvar("svr_pezbots") == "")			        setdvar("svr_pezbots", 0);
	if (getdvar("svr_pezbots_axis") == "")			    setdvar("svr_pezbots_axis", 0);
	if (getdvar("svr_pezbots_allies") == "")			setdvar("svr_pezbots_allies", 0);
	if (getdvar("svr_pezbots_dewards") == "")			setdvar("svr_pezbots_dewards", 0);
	if (getdvar("svr_pezbots_drawdebug") == "")		setdvar("svr_pezbots_drawdebug", 0);
	if (getdvar("svr_pezbots_skill") == "")			setdvar("svr_pezbots_skill", 1.0);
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
	if (getdvar("svr_pezbots_spawnprotect") == "")      setdvar("svr_pezbots_spawnprotect", 3);
	if (getdvar("svr_pezbots_spawnprotect_bots") == "") setdvar("svr_pezbots_spawnprotect_bots", 0);
	if (getdvar("svr_pezbots_camp") == "")              setdvar("svr_pezbots_camp", 1);
	if (getdvar("svr_pezbots_camp_time") == "")         setdvar("svr_pezbots_camp_time", 20);
	if (getdvar("svr_pezbots_camp_warn") == "")         setdvar("svr_pezbots_camp_warn", 10);
	if (getdvar("svr_pezbots_camp_radius") == "")       setdvar("svr_pezbots_camp_radius", 300);
	
	level.maxroundCount = getdvarint("svr_pezbots_roundCount", 2, 0, 32, "int");
	level.roundCount = getdvarint("tdm_roundCount", 0, 0, 32, "int");
	level.botbattlechatter = getdvarint("svr_pezbots_chatter", 1, 0, 1, "int");

	// 013p: configuracion en cache, lista compartida de jugadores y datos de IA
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
    // fin gemini sugerencia

    // proteccion de aparicion para humanos y bots (ver PezAI_SpawnProtInit)
    level.pezSpawnProtLabel = &"Protegido por KenoConejo: ";
    precacheString(level.pezSpawnProtLabel);
    thread PezAI_SpawnProtInit();

    // detector de campers para humanos sin francotirador (ver PezCamp_Init)
    PezCamp_Precache();
    thread PezCamp_Init();

}

////////////////////////////////////////////////////////////
// 
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// 
////////////////////////////////////////////////////////////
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

/////////////////////////////////////////////////////////////
// monitors player movement for "Obvious" sentient behaviours
// also checks for buggy bots and kills them
/////////////////////////////////////////////////////////////
MonitorPlayerMovement()
{
	while(1)
    {
        if(isDefined(level.players))
        {
            for(i = 0; i < level.players.size; i++)
            {
                player = level.players[i];
	            if(player.sessionstate == "playing")
	            {
	                if(!isdefined(player.lastOrigin))
	                {
	                    player.lastOrigin = player.origin;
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
	                    if(player.fVelSquared <= 4 && !player IsStunned())
	                    {
	                        player.buggyBotCounter++;
                        }
	                    else
	                    {
	                        player.buggyBotCounter = 0;
	                    }
						
						if(isdefined(level.killpoints))
						{
						    for(k = 0; k < level.killpointCount; k++)
						    {
						        if(DistanceSquared(player.origin, level.killpoints[k].origin) <= 200)
							    {
						            player BotSuicide(k);
							    }
						    }
						}
  	  
                        //stuck so reset
	  	                if(player.buggyBotCounter >= 20)
	  	                {
	  	                    player BotReset();    
		                }
		            }
	            }
            }
        }
        wait 0.1;
    }
}

/////////////////////////////////////////
// can we debugdraw???
////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// 
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
//
////////////////////////////////////////////////////////////
endMap()
{
	map = getDvar("mapname");
	type = getDvar("g_gametype");
 
	loadMap(map, type);
}

////////////////////////////////////////////////////////////
//
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
//
////////////////////////////////////////////////////////////
AddTargetable(name)
{
    i = self.targetables.size;
    self.targetables[i] = spawn("script_origin", (0,0,0));
    wait 0.05;
    self.targetables[i] linkto(self, name, (0,0,0), (0,0,0));
}

////////////////////////////////////////////////////////////
// initialises target positions on bot
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// 
////////////////////////////////////////////////////////////
Developer()
{
   wait 10;
   setdvar("developer_script", 0);
}

////////////////////////////////////////////////////////////
// Destroys target positions on bot
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// gets a target position
////////////////////////////////////////////////////////////
GetTargetablePos()
{
    if(isdefined(self.targetables))
    {
        return self.targetables[randomint(self.targetables.size)] GetOrigin();
    }

    return self GetEye(); 
}

////////////////////////////////////////////////////////////
// resets a bot
////////////////////////////////////////////////////////////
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
	self.flankSide = (randomIntRange(0,2) - 0.1) * 2.0;
	self.fTargetMemory = gettime()-15000;
	self.rememberedTarget = undefined;
	self.iShouldCrouch = randomIntRange(0,2);
  
    iprintln("Map violation: " + self.name + ", Killpoint " + location);
	println("Map violation: " + self.name + ", Killpoint " + location);
	self Suicide();
}

////////////////////////////////////////////////////////////
// resets a bot
////////////////////////////////////////////////////////////
BotReset()
{
    self notify("BotReset");
  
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
	self.flankSide = (randomIntRange(0,2) - 0.1) * 2.0;
	self.fTargetMemory = gettime()-15000;
	self.rememberedTarget = undefined;
	self.iShouldCrouch = randomIntRange(0,2);
  
    self PezAI_ResetTransient();

    self SetAnim(self.weaponPrefix, self.stance, "walk");
}

////////////////////////////////////////////////////////////
// called when bot connects, restarts threads if they were stopped by disconnect
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// called when bot disconnects
////////////////////////////////////////////////////////////
Disconnected()
{

}

////////////////////////////////////////////////////////////
// kicks all bots
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// kicks all bots
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// kicks all bots
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// 
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// returns one of the buttons pressed
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Start in dev mode 
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Add Hud Text
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// returns an index to the nearest spawnpoint
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Changes waypoint type
////////////////////////////////////////////////////////////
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
   
////////////////////////////////////////////////////////////
// Adds a waypoint to the static waypoint list
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Adds a waypoint to the static waypoint list
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Adds a kill point to the killpoint list
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Adds a climbing waypoint to the static waypoint list
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// removes a waypoint from the static waypoint list
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
//Links one waypoint to another
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
//Links one waypoint to another
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
//Breaks the link between two waypoints
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Saves waypoints out to a file
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Rank up
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// start in normal mode
///////////////////////////////////////////////////////////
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

    // PeZBOT Revival 0.0.16:
    // The Start New Server menu can request up to 30 bots. On a listen server,
    // reserve slots already occupied by the host/players and clamp the initial
    // bot spawn count to the actual free sv_maxclients capacity.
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

////////////////////////////////////////////////////////////
// 
///////////////////////////////////////////////////////////
TestClient(team)
{
	self endon( "disconnect" );

	while(!isdefined(self.pers["team"]))
		wait .05;

	self notify("menuresponse", game["menu_team"], team);
	wait 0.5;
    model = [];
	rnd = [];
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
		    if(getdvar("svr_pezbots_modelchoice") == "1") rnd = 10;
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

    if(perkRoll < 40)
        self setPerk("specialty_bulletdamage");       // Stopping Power - 40%
    else if(perkRoll < 55)
        self setPerk("specialty_armorvest");          // Juggernaut - 15%
    else if(perkRoll < 70)
        self setPerk("specialty_gpsjammer");          // UAV Jammer - 15%
    else if(perkRoll < 85)
        self setPerk("specialty_explosivedamage");    // Sonic Boom - 15%
    else
        self setPerk("specialty_bulletpenetration");  // Deep Impact - 15%
}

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

////////////////////////////////////////////////////////////
// picks a random actual weapon
////////////////////////////////////////////////////////////
PickRandomActualWeapon()
{
    weaponCount = int(TableLookup("weapons/mp/PeZBOT_WeaponDefs.csv", 0, 0, 2));

    randomWeapon = 1 + randomintrange(0, weaponCount+1);
  
    self.actualWeapon = TableLookup("weapons/mp/PeZBOT_WeaponDefs.csv", 0, randomWeapon, 1);
    self.maxEngageRange = int(TableLookup("weapons/mp/PeZBOT_WeaponDefs.csv", 0, randomWeapon, 2));
}

////////////////////////////////////////////////////////////
// this spams weapon changes so they actually take effect.. sheesh!
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// weapon // current weapon
// stance // stand, crouch, prone
// movementType // idle, walk, run, back, left, right, fire
///////////////////////////////////////////////////////////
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

    // 013p: si el arma de animacion ya esta en la mano no se vuelve a quitar/dar/cambiar.
    // MonitorMovement llama a SetAnim cada 0.2s por bot y cada llamada hacia ~8 llamadas
    // nativas. GetCurrentWeapon() hace que tras disparar o lanzar una granada (que cambian
    // el arma) la animacion se restaure sola en la siguiente llamada.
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

////////////////////////////////////////////////////////////
// 
///////////////////////////////////////////////////////////
VectorCross( v1, v2 )
{
	return ( v1[1]*v2[2] - v1[2]*v2[1], v1[2]*v2[0] - v1[0]*v2[2], v1[0]*v2[1] - v1[1]*v2[0] );
}

////////////////////////////////////////////////////////////
// offsets the eye pos a bit higher
///////////////////////////////////////////////////////////
GetEyePos()
{
    return (self getEye() + (0,0,20));
}

////////////////////////////////////////////////////////////
// IsFacingAtTarget
///////////////////////////////////////////////////////////
IsFacingAtTarget(target)
{
    if(!isDefined(target))
    {
        return false;
    }
  
    dirToTarget = VectorNormalize(target.origin-self.origin);
  
    forward = AnglesToForward(self GetPlayerAngles());
  
    dot = vectordot(dirToTarget, forward);
  
    if(dot > 0.75)
    {
        return true;
    }
  
  return false;

}

////////////////////////////////////////////////////////////
// CanSeeTarget
///////////////////////////////////////////////////////////
CanSeeTarget()
{
    if(!isDefined(self.bestTarget))
    {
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

////////////////////////////////////////////////////////////
// returns true if shooting, moving over a certain speed (depending on skill) etc..
// obviousTo is the player they are being obvious to
// also checks the maxEngageRange of obviousTo, if too far away ignore
////////////////////////////////////////////////////////////
IsBeingObvious(obviousTo)
{
    if(isdefined(self.hasChopperTarget) && self.hasChopperTarget == true)
	{
	    return true;
	}
  
    // 013p: distancias al cuadrado (sin raiz cuadrada). Las reglas son las de siempre:
    // un objetivo quieto y lejos de un bot no se delata, de modo que la ventaja de los
    // francotiradores humanos se mantiene intacta.
    obviousDistSq = DistanceSquared(obviousTo.origin, self.origin);

    //check obvious distance agains maxEnageRange
    if(obviousDistSq > (obviousTo.maxEngageRange * obviousTo.maxEngageRange))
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

////////////////////////////////////////////////////////////
// CanSee a player?
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// CanSee a position
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// snaffled from gametypes/dom.gsc
///////////////////////////////////////////////////////////
getFlagTeam()
{
	return self.useObj maps\mp\gametypes\_gameobjects::getOwnerTeam();
}

////////////////////////////////////////////////////////////
// process commands from other players
///////////////////////////////////////////////////////////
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


////////////////////////////////////////////////////////////
// Revival 0.0.26-test: investigate the last known position of a recent attacker.
// Returns true when this temporary tactical goal took ownership of movement.
///////////////////////////////////////////////////////////
TryDamageMemoryPursuit()
{
    if(!isDefined(self.revivalLastAttackerTime) || self.revivalLastAttackerTime <= 0)
    {
        return false;
    }

    // Keep the reaction short so objective play still wins over old information.
    if((gettime() - self.revivalLastAttackerTime) > 4500)
    {
        self.revivalLastAttacker = undefined;
        self.revivalLastAttackerPos = undefined;
        self.revivalLastAttackerTime = 0;

    // Revival 0.0.27-test: per-bot tactical utility temperament.
    if(!isDefined(self.revivalUtilityBias))
    {
        self.revivalUtilityBias = randomIntRange(20, 81);
    }
    self.revivalNextUtilityTime = gettime() + randomIntRange(1500, 5000);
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

////////////////////////////////////////////////////////////
// Try play the current game type
///////////////////////////////////////////////////////////
TryPlayGame()
{

    //clear movein commands from leader if we have called it last frame
    if(isDefined(self.leader) && isDefined(self.bFollowTheLeader))
    {
        if(self.bFollowTheLeader == false && isDefined(self.leader.commandIssued) && self.leader.commandIssued == "2")
        {
            self.leader.commandIssued = "-1";
        }
    }

     //suppressing fire
    if(isDefined(self.bSuppressingFire) && self.bSuppressingFire && isDefined(self.leader) && isDefined(self.suppressTarget))
    {
        //can see the target or close enough to the leader..
        if(self CanSeePos(self.suppressTarget) || DistanceSquared(self.origin, self.leader.origin) <= (300*300))
        {
            self.state = "suppressingFire";
            if(self.state != "suppressingFire")
            {
                self BotGoal_ClearGoals();
            }
        }
        else //cant see target, so move to leader, he must be able to see it to have issued the command
        {
            self.vObjectivePos = self.leader.origin;
            self BotGoal_EnterGoal("DynWaypointFollowGoal");
        }
    }
    else
    //Follow the leader
    if(isDefined(self.bFollowTheLeader) && self.bFollowTheLeader && isDefined(self.leader))
    {
        leaderDistance = DistanceSquared(self.origin, self.leader.origin);
        //too far away from leader
        if(leaderDistance > (1000*1000))
        {
            self.bFollowTheLeader = false;
            self BotGoal_ClearGoals();
        }
        else
        if(leaderDistance > (200*200))
        {
            self.state = "followTheLeader";  
            self.vObjectivePos = self.leader.origin;
            self BotGoal_EnterGoal("DynWaypointFollowGoal");
        }
    }
    else
    //Hold position
    if(isDefined(self.bHoldPosition) && self.bHoldPosition && isDefined(self.leader))
    {
        self.state = "idle";  
        self.vObjectivePos = self.origin;
        self BotGoal_ClearGoals();
    }
    else
    // Revival 0.0.26-test: if recently hit by an unseen enemy, briefly investigate
    // the attacker's last known waypoint before returning to normal gametype logic.
    if(self TryDamageMemoryPursuit())
    {
        return;
    }
    else  
    if(level.gametype == "dom")
    {
        if(self.state != "dom")
        {
            self BotGoal_ClearGoals();
        }
        self.state = "dom";
		level.minDistToObj = 1000;
    }
    else //headquarters
    if(level.gametype == "koth")
    {
        if(self.state != "koth")
        {
            self BotGoal_ClearGoals();
        }
        self.state = "koth";
		level.minDistToObj = 1000;
    }
    else //search and destroy
    if(level.gametype == "sd")
    {
        self.state = "sd";
        if(self.state != "sd")
        {
            self BotGoal_ClearGoals();
        }
		level.minDistToObj = 1000;
    }
    else //sabotage
    if(level.gametype == "sab")
    {
        self.state = "sab";
        if(self.state != "sab")
        {
            self BotGoal_ClearGoals();
        }
		level.minDistToObj = 1000;
    }
    else
    if(level.gametype == "dm" || level.gametype == "war")
    {
        if(isDefined(self.bestTarget))
        {
            //use position of nearest waypoint so not as to go wandering off
            //zombie mods probably want to just set the objective pos as self.bestTarget.origin so they can get into melee range
            self PezAI_HuntBestTarget();
        }
        else
        {
            // Revival 0.0.28-test: when TDM/FFA bots have no immediate enemy,
            // do not loiter around their spawn waiting for TargetBestEnemy.
            // Pick a temporary, traffic/death-aware exploration waypoint and
            // push into the map. Each bot samples a different candidate set, so
            // a freshly spawned team naturally fans out instead of marching to
            // one global destination.
            self TryForwardPressure();
        }
		level.minDistToObj = 200;
    }
}

////////////////////////////////////////////////////////////
// Revival 0.0.29-test - Human Frontline Guidance
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Revival 0.0.28-test - Forward Pressure / Spawn Escape
////////////////////////////////////////////////////////////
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

    // 0.0.29-test: periodically sample the real human teammate as a soft
    // frontline reference. The target below remains an independently selected
    // waypoint; this only biases which sector wins the sample.
    humanGuideActive = self RefreshHumanFrontlineGuide();

    if(self.revivalPushTargetWp >= 0 && self.revivalPushTargetWp < level.waypointCount && now < self.revivalPushTargetUntil)
    {
        targetPos = level.waypoints[self.revivalPushTargetWp].origin;
        if(DistanceSquared(self.origin, targetPos) > (220 * 220))
            targetValid = true;
    }

    if(!targetValid)
    {
        bestWp = -1;
        bestScore = -99999999.0;
        teamForDanger = "";
        if(isDefined(self.pers["team"]))
            teamForDanger = self.pers["team"];

        // Twelve random samples keep this cheap even on 600+ node graphs.
        // The three roles alter how strongly distance from this life's spawn
        // matters, while randomness prevents deterministic team-wide choices.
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

            // Revival 0.0.29-test: if the human teammate has established a
            // useful forward sector, favor waypoints in the same broad area.
            // The strongest reward is roughly 350-1000 units from the human,
            // deliberately avoiding a direct follow/stack-on-player target.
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

    self SetObjectivePos(level.waypoints[self.revivalPushTargetWp].origin);
    self PathToObjective();
    return true;
}

////////////////////////////////////////////////////////////
// Decide whether to follow static waypoints or path dynamically
////////////////////////////////////////////////////////////
PathToObjective()
{

    if(self IsStunned())
    {
        return;
    }
    //dist = randomIntRange(300, 700);
    //crouch when closer to objective, otherwise stand
    if(Distance(self.origin, self.vObjectivePos) < self.botCrouchObj && self.iShouldCrouch == 1)
    {
        self.stance = "crouch";
    }
    else
    {
        self.stance = "stand";
    }
  
    //waypoints are closer to our objective so path using waypoints
    if(isDefined(level.waypoints) && level.waypointCount > 0 && self AnyWaypointCloserToObjectiveThanMe(self.vObjectivePos))
    { 
        if(self.currentStaticWp == -1)
        {
            wpPos = level.waypoints[GetNearestStaticWaypoint(self.origin)].origin;
      
            wpPos = (wpPos[0], wpPos[1], self.origin[2]);
 
            distance = Distance(self.origin, wpPos);
//          print3d(self.origin, "Distance: " + distance, (1,0,0), 2);
            if(distance <= (self.fMoveSpeed+5.0)) //close enough to waypoint so start following
            {
                self BotGoal_EnterGoal("StaticWaypointFollowGoal");
            }
            else //too far from waypoint so move over to it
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

////////////////////////////////////////////////////////////
// Permite a los bots activar sus rachas de bajas (UAV y
// ataque aereo), descartando el helicoptero si lo reciben.
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// 
///////////////////////////////////////////////////////////
PeZBOTMainLoop()
{
	self endon( "disconnect" );

    self.bThreadsRunning = true;
  
    // Revival 0.0.30-test: respect the stock CoD4 prematch freeze. Bots are
    // allowed to spawn with the map, but their AI threads do not start until
    // the same prematch period that freezes human players has ended.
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

    // Revival 0.0.28-test: remember this life's spawn and give each bot a
    // lightweight forward-pressure personality. 0 = local guard, 1 = pusher,
    // 2 = wide explorer. The role only affects idle navigation; combat and
    // gametype objectives keep priority.
    self.revivalSpawnOrigin = self.origin;
    self.revivalSpawnTime = gettime();
    self.revivalPushTargetWp = -1;
    self.revivalPushTargetUntil = 0;

    // Revival 0.0.29-test: intermittent human-frontline guidance. Bots do not
    // follow the player entity; they only remember the human teammate's current
    // waypoint sector for a few seconds and use it as a soft navigation bias.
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
	self.flankSide = (randomIntRange(0,2) - 0.1) * 2.0;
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
        // Keep the bot AI paused during any later prematch/round-start gate as
        // well. This matters for round-based modes where players can be frozen
        // again between rounds. No pathing, combat, or utility decisions run
        // until normal play resumes.
	    while(self.sessionstate != "playing" || (isDefined(level.inPrematchPeriod) && level.inPrematchPeriod) || (isDefined(level.gameEnded) && level.gameEnded))
	    {
            self notify("BotMovementComplete");
            self notify("StopShooting");
            self.bShooting = false;
            self.bThrowingGrenade = false;
            self.bMeleeAttacking = false;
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
                    // Revival 0.0.6:
                    // Evaluate target visibility once for this combat decision pass.
                    // Vanilla/Revival 0.0.5 could call CanSeeTarget() again in the
                    // chopper branch, repeating smoke/FOV/trace work.
                    targetVisibleThisPass = self CanSeeTarget();

                    if(targetVisibleThisPass)
                    {
                        self.bFaceNearestEnemy = true;
            
                        //only shoot if facing target
                        if(self IsFacingAtTarget(self.bestTarget))
                        {
							dist = distance(self.origin, self.bestTarget.origin);
							if(dist < 100)
							{
								self thread StabKnife(dist, self.bestTarget);
								self waittill("StopShooting");
								
							}
                            // 013p: tiempo de reaccion humano antes de disparar o lanzar utilidad
                            if(self PezAI_CanFireNow())
                            {
                                // Revival 0.0.27-test: contextual tactical utility.
                                if(!self PezAI_IsSpawnProtected() && self ShouldUseTacticalUtility(dist))
                                {
                                    self thread ThrowGrenade(dist);
                                    self waittill("StopShooting");
                                }
                                else
                                {
                                    self thread ShootWeapon();
                                }
                            }
							
							if(level.botbattlechatter)
							{
								self.speak = randomInt(180);
								if(self.speak == 1)
								{
									self thread soundMPChatter();
								}
							}
                        }
  
                        //Dodge (mas frecuente y activo al iniciar combate, como un jugador humano)
                        if(self.currentGoal == "none" || (gettime()-self.dodgeTimer) > randomintrange(450, 850) || isdefined(self.vDodgeObjective))
                        {
//                          Print3d(self.origin + (0,0,70), "dodging", (1,0,0), 4);
                            self.dodgeTimer = gettime();
                            if(isDefined(level.waypoints) && level.waypointCount > 0)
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
                            else //NADE!!
                            {
                                self thread ThrowGrenade(dist);
                                self waittill("StopShooting");
                            }
                        }
					} 
                    else //try see target, etc
                    {
                        self StopShooting();
                        self TryPlayGame();
                    }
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


////////////////////////////////////////////////////////////
// 
///////////////////////////////////////////////////////////
CanMove(from, direction, distance)
{
  //ray cast against everything
  trace = bulletTrace(from, from + (direction * distance), true, self);

  //line to collision is red
//  line(from, trace["position"], (1,0,0));

//  print3d( self.origin + ( 0, 0, 65 ),"Fraction " + trace["fraction"], (1,0,0), 2);
 
  return (trace["fraction"] == 1.0);
}

////////////////////////////////////////////////////////////
// 
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// stops shooting by freezing controls
////////////////////////////////////////////////////////////
StopShooting()
{
  self notify("StopShooting");
  self freezecontrols(true);
  self.bShooting = false;
  self.bThrowingGrenade = false;
}

////////////////////////////////////////////////////////////
// noob hax, this just lets the test client jiggle happen for a bit so it can shoot
// fix this later, its BAAD MMKAY
///////////////////////////////////////////////////////////
ShootWeapon()
{
	self endon("StopShooting");
	self endon("disconnect");
	self endon("killed_player");
	
  if(self.bShooting || self.state == "climb" || (isDefined(level.gameEnded) && level.gameEnded) || (isDefined(level.inPrematchPeriod) && level.inPrematchPeriod))
  {
    self.bShooting = false;
	return;
  }
  
//  println("enter shoot");

  self.pers["weapon"] = self.actualWeapon;

  // 013p: si el arma real ya esta en la mano solo se rellena el cargador
  // (antes: 5 llamadas nativas por cada rafaga y por bot)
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
    // 013p: skill en cache (level.pezSkill = dvar svr_pezbots_skill limitado a 0..1)
    skill = level.pezSkill;
    
    self freezecontrols(false);
    self.bShooting = true;
    wait 0.1+(skill*0.3);
    self freezecontrols(true);
    self.bShooting = false;
  }
  
  self notify("StopShooting");
  
//  println("exit shoot");
  
}

////////////////////////////////////////////////////////////
// noob hax, this just lets the test client jiggle happen for a bit so it can shoot
// fix this later, its BAAD MMKAY
///////////////////////////////////////////////////////////
ShouldUseTacticalUtility(dist)
{
    if(!isDefined(self.revivalNextUtilityTime))
        self.revivalNextUtilityTime = 0;

    if(gettime() < self.revivalNextUtilityTime)
        return false;

    if(dist < 180 || dist > 1400)
        return false;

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

////////////////////////////////////////////////////////////
// Revival 0.0.27-test: weighted tactical utility selection.
////////////////////////////////////////////////////////////
ThrowGrenade(dist)
{
	self endon("StopShooting");
	self endon("disconnect");
	self endon("killed_player");
	
    if(self.bThrowingGrenade || self PezAI_IsSpawnProtected() || (isDefined(level.gameEnded) && level.gameEnded) || (isDefined(level.inPrematchPeriod) && level.inPrematchPeriod))
    {
        self notify("StopShooting");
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

////////////////////////////////////////////////////////////
// 
///////////////////////////////////////////////////////////
StabKnife(dist, target)
{
	self endon("StopShooting");
	self endon("disconnect");
	self endon("killed_player");
	self endon("dead");
	
    if(self.bShooting)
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
	wait 0.4;
	self playsound("melee_knife_stab");
	wait 0.4;
	if(target.sessionstate == "playing") target thread [[level.callbackPlayerDamage]](self, self, 100, 0, "MOD_MELEE", self.actualWeapon, self.origin, self.origin, "none", 0);

    self freezecontrols(true);
	self.bShooting = false;
    self SetAnim(self.weaponPrefix, "stand", "walk");

    self notify("StopShooting");
}

////////////////////////////////////////////////////////////
// returns true if attacker attacked me
///////////////////////////////////////////////////////////
AttackedMe(attacker)
{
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

////////////////////////////////////////////////////////////
//
////////////////////////////////////////////////////////////
SetBotAngles(angles)
{
    self setplayerangles(angles);

}

////////////////////////////////////////////////////////////
// will try target nearest enemy
// if someone is attacking the bot, and the bot can see its attacker, it will use that target
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// 
///////////////////////////////////////////////////////////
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
  
  //play correct anim for movement
	// 013p: un bot que ya esta en su destino conserva su animacion (MonitorMovement se encarga del "idle").
	// Antes, un bot parado en un objetivo alternaba cada 0.1s entre "walk" (aqui) y "craim" (MonitorMovement).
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

////////////////////////////////////////////////////////////
// push self out of other players
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Monitors the movement speed and anim based on direction
///////////////////////////////////////////////////////////
MonitorMovement()
{
	self endon("BotMovementComplete");
	self endon("disconnect");
	self endon("killed_player");
    self endon("BotReset");

    // 0.0.37-test: Track actual horizontal displacement separately from the
    // requested movement state. PeZBOT can retain a walk/run request while
    // physically stationary, which leaves the testclient model cycling its legs.
    previousAnimOrigin = self.origin;

    while(1)
    {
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
			
			//running
			else
			if(self.fBaseMoveSpeed > 8.5 && self.stance != "crouch")
			{
				if(isdefined(dist) && dist >= self.botRunDist)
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
			else //walking
			{
				newMoveType = "walk";
				self.fMoveSpeed = self.botwalkspeed;
			}
		}

    //shooting, keep moving actively like a human player
    if(self.bShooting)
    {
        self.fMoveSpeed = self.botwalkspeed * 0.85;
    }    

    if(!self.bThrowingGrenade)
    {
        // 0.0.37-test: Reconcile locomotion animation with actual horizontal
        // displacement. This changes presentation only; fMoveSpeed, movement
        // targets, BotMoveThread(), and SetOrigin locomotion remain untouched.
        currentAnimOrigin = self.origin;
        actualMoveDistance = Distance((currentAnimOrigin[0], currentAnimOrigin[1], 0), (previousAnimOrigin[0], previousAnimOrigin[1], 0));

        if((newMoveType == "walk" || newMoveType == "run") && actualMoveDistance <= 1.0)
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

    wait 0.2;
  }

}

////////////////////////////////////////////////////////////
// 
///////////////////////////////////////////////////////////
BotMoveThread()
{
	self endon("BotMovementComplete");
	self endon("disconnect");
	self endon("killed_player");
  self endon("BotReset");
  
  if(self.bPlantingBomb)
  {
     self notify( "BotMovementComplete" );
	 //self thread PlantBomb();
  }
  
  while(1)
  {
    if(self IsStunned()/* || level.gameEnded || level.inPrematchPeriod*/)
    {
      self notify( "BotMovementComplete" );
    }
	
  
//    moveTarget = (self.vMoveTarget[0], self.vMoveTarget[1], self.origin[2]);
    moveTarget = self.vMoveTarget;
    distance = Distance(moveTarget, self.origin);
    if(distance <= self.fMoveSpeed)
    {
//      self.attachmentMover.origin = moveTarget;
      self SetOrigin(moveTarget);
      self PushOutOfPlayers();
      self notify( "BotMovementComplete" );
    }
    else
    {
      // Revival 0.0.5:
      // Keep the smoother 0.0.4 turn behavior, but prevent stale direction
      // from carrying across unrelated movement segments and guard against
      // smoothing through world geometry.
      targetMoveDirection = VectorNormalize(moveTarget-self.origin);
      moveDistance = Distance(self.origin, moveTarget);

      // Revival 0.0.7:
      // Apply a small local spacing bias away from nearby teammates.
      // This is steering only: no player is teleported or pushed.
      // Keep the radius small so authored waypoint intent remains dominant.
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

      // Reset directional history when this movement target changes.
      if(!isdefined(self.vRevivalMoveTarget) || Distance(self.vRevivalMoveTarget, moveTarget) > 1)
      {
        self.vRevivalMoveTarget = moveTarget;
        self.vRevivalMoveDirection = targetMoveDirection;
      }
      else
      {
        // Near the destination use the direct authored path direction.
        // This reduces overshoot/rubberbanding at waypoint arrival.
        if(moveDistance < (self.fMoveSpeed * 3))
        {
          self.vRevivalMoveDirection = targetMoveDirection;
        }
        else
        {
          self.vRevivalMoveDirection = VectorNormalize(VectorSmooth(self.vRevivalMoveDirection, targetMoveDirection, 0.35));
        }
      }

      proposedMove = self.origin + (self.vRevivalMoveDirection * self.fMoveSpeed);

      // Reject a smoothed step that would cross world geometry.
      // Fall back to the direct waypoint direction for this update.
      moveTrace = bulletTrace(self.origin + (0,0,20), proposedMove + (0,0,20), false, self);

      if(moveTrace["fraction"] < 1 && !isdefined(moveTrace["entity"]))
      {
        self.vRevivalMoveDirection = targetMoveDirection;
        proposedMove = self.origin + (targetMoveDirection * self.fMoveSpeed);
      }

//      self.attachmentMover.origin = proposedMove;
      self SetOrigin(proposedMove);
      self PushOutOfPlayers();
    }
    wait 0.05;
  }
}

////////////////////////////////////////////////////////////
// smooth between two vectors by factor 'fFactor' in the form (vC = (vA * (1-factor)) + (vB * factor));)
///////////////////////////////////////////////////////////
VectorSmooth(vA, vB, fFactor)
{
  fFactorRecip = 1.0-fFactor;
  
  vRVal = ((vA * fFactorRecip) + (vB * fFactor));
  
  return vRVal;
}

////////////////////////////////////////////////////////////
// 
///////////////////////////////////////////////////////////
IsEnemyChopper()
{

  if(level.chopper.pers["team"] != self.pers["team"])
  {
    return (true);
  }
  
  return (false);
}

////////////////////////////////////////////////////////////
// 
///////////////////////////////////////////////////////////
IsEnemy(player)
{
  // 013p: level.pezIsDM se calcula una vez en init() (antes: getdvar("g_gametype") en cada llamada)
  if(player != self && player.sessionteam != "spectator" && player.pers["team"] != "spectator" && (player.pers["team"] != self.pers["team"] || level.pezIsDM))
  {
    return (true);
  }
  
  return (false);
}


////////////////////////////////////////////////////////////
// finds a safe spot to move to in the direction specified
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Starts a bot goal thread
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Ends all current goal threads
///////////////////////////////////////////////////////////
BotGoal_ClearGoals()
{
  self notify ( "MeleeCombatGoalComplete" );
  self notify ( "DynWaypointFollowGoalComplete" );
  self notify ( "StaticWaypointFollowGoalComplete" );
  self.currentStaticWp = -1;
  self.currentGoal = "none";
}

////////////////////////////////////////////////////////////
// Melee combat goal for bot (Stabs, keeps in range etc)
///////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
//
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Clamp a in between min and max
////////////////////////////////////////////////////////////
Clamp(min, a, max)
{
  return max(min(a, max), min);
}

////////////////////////////////////////////////////////////
// Builds a dynamic list of waypoints for the bot to follow, uses brute force wall following, 
// looks for exits nearest target direction, HAX!!! etc... ;)
// This function is still kinda bruteforce and dodgy but it will do for now :D
////////////////////////////////////////////////////////////
BuildDynWaypointList()
{

  self.dynWaypointCount = 0;
  self.currDynWaypoint = 0;

  from = self.origin + (0,0,30);
//  direction = anglesToForward(self getplayerangles());
  enemydirection = VectorNormalize(self.vObjectivePos - from);
  direction = enemydirection;
  distance = 30.0;
  self.dynWaypointList = [];
  bCanTurnToTarget = true; // if true we can turn to try go towards our target
  maxWaypointCount = randomintrange(40, 60);
  lastWallDirection = (1,0,0);
  bValidLastWallDirection = false;
  
  while(self.dynWaypointCount < maxWaypointCount)
  {
    
    //add a waypoint
    self.dynWaypointList[self.dynWaypointCount] = ClampWpToGround(from);
    self.dynWaypointCount++;
  
    trace = bulletTrace(from, from + (direction * distance), false, self);

    enemydirection = VectorNormalize(self.vObjectivePos - from);
    
    //didnt hit keep moving
    if(trace["fraction"] == 1)
    {
      from = trace["position"];
      
      //add a waypoint
      self.dynWaypointList[self.dynWaypointCount] = ClampWpToGround(from);
      self.dynWaypointCount++;
      
      //move towards target
      if(bCanTurnToTarget)
      {
        direction = enemydirection;
        bValidLastWallDirection = false;
      }
      else //see if we need to keep following wall
      {
        //try keep following wall
        if(bValidLastWallDirection)
        {
          //trace
          trace = bulletTrace(from, from + (lastWallDirection * distance * 2.0), false, self);
          
          //wall no longer there, head that way
          if(trace["fraction"] == 1)
          {
            direction = lastWallDirection;
            from = trace["position"];
            dot = vectorDot(enemydirection, direction);
            if(dot > 0.5)
            {
              bCanTurnToTarget = true;
            }
            bValidLastWallDirection = false;
          }
        }
        else //still next to wall keep going straight ahead
        {
          bCanTurnToTarget = false;
        }
      }
    }
    else // hit something, navigate around it
    {
      //dont turn to target we need to navigate around collision    
      bCanTurnToTarget = false;
      
      //get collision normal and position    
      colNormal = trace["normal"];
      colPos = trace["position"];
        
      //move out from collision
//      from = colPos + (colNormal * 20.0);
      from = colPos + (VectorNormalize(VectorSmooth(direction * -1.0, colNormal, 0.5)) * 20.0); //normals are dodgy, especially on corrigated iron, use a fake normal
      
      tanDirection = VectorCross(direction * -1.0, (0,0,1));
      //tanDirection = VectorCross(colNormal, (0,0,1));

      //we were already traveling along a wall, pick tangent direction that keeps us going forwards
      if(bValidLastWallDirection)
      {
        dot = vectordot(lastWallDirection * -1.0, tanDirection);
        
        if(dot < 0)
        {
          tanDirection = tanDirection * -1.0;
        }
        
        lastWallDirection = colNormal * -1.0;
        bValidLastWallDirection = true;
        direction = tanDirection;
      }
      else //choose direction that best matches target dir
      {
        dot = vectordot(enemydirection, tanDirection);
        
        if(dot < 0)
        {
          tanDirection = tanDirection * -1.0;
        }
        
        lastWallDirection = colNormal * -1.0;
        bValidLastWallDirection = true;
        direction = tanDirection;
      }
    }
   
    //end of waypoint list
    if(Distance(self.vObjectivePos, from) <= (distance+5.0))
    {
      return true; 
    }
    
  }
    
  return true;
}

////////////////////////////////////////////////////////////
// Dynamic waypoint follow goal, follows a dynamically generated list of waypoints
///////////////////////////////////////////////////////////
BotGoal_DynWaypointFollowGoal()
{
  self endon ( "DynWaypointFollowGoalComplete" );
	self endon( "disconnect" );
	self endon("killed_player");
  
  //build waypoint list
  self BuildDynWaypointList();
  
  while(1)
  {
    tempWp = (self.dynWaypointList[self.currDynWaypoint][0], self.dynWaypointList[self.currDynWaypoint][1], self.origin[2]);

    //prevent enemy facing
    if(self CanSeeTarget())
    {
      self.bFaceNearestEnemy = true;
    }
    else
    {
      self.bFaceNearestEnemy = false;
      //face movement direction        
      self SetBotAngles(vectorToAngles(VectorNormalize(VectorSmooth(anglesToForward(self getplayerangles()), VectorNormalize(tempWp-self.origin), 0.14))));
    }
    
    distToWp = Distance(tempWp, self.origin);

    if(distToWp <= (self.fMoveSpeed+5.0))
    {
      self.currDynWaypoint++;
      
      if(self.currDynWaypoint >= self.dynWaypointCount)
      {
        self.currentGoal = "none";
        self notify ( "DynWaypointFollowGoalComplete" );
      }
      else
      {
        tempWp = (self.dynWaypointList[self.currDynWaypoint][0], self.dynWaypointList[self.currDynWaypoint][1], self.origin[2]);
       

          self BotMove(tempWp, self.botwalkspeed);

      }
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
    //draw waypointlist
    self DrawDynWaypointList();
    wait 0.05;
  }
}

////////////////////////////////////////////////////////////
// debug draw dynamic waypoint list
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// static waypoint implementation
// 1. Array of waypoints, each waypoint has a type (stand, crouch, prone, camp, climb, etc), and a position on the ground.
// 2. Array of connectivity, list of children for each waypoint
// Reasoning: Easy to find closest waypoint, and traverse children using connectivity
////////////////////////////////////////////////////////////

////////////////////////////////////////////////////////////
// converts a string into a float
////////////////////////////////////////////////////////////
atof(string)
{
  setdvar("temp_float", string);
  return getdvarfloat("temp_float");
}

////////////////////////////////////////////////////////////
// converts a string into an integer
////////////////////////////////////////////////////////////
atoi(string)
{
  setdvar("temp_int", string);
  return getdvarint("temp_int");
}

////////////////////////////////////////////////////////////
// Loads static waypoint list from file
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// debug draw spawns, domination flags, hqs, bombs etc..
////////////////////////////////////////////////////////////
DrawLOI(pos, code)
{

  line(pos + (20,0,0), pos + (-20,0,0), (1,0.75, 0));
  line(pos + (0,20,0), pos + (0,-20,0), (1,0.75, 0));
  line(pos + (0,0,20), pos + (0,0,-20), (1,0.75, 0));
  
  Print3d(pos, code, (1,0,0), 4);

}

////////////////////////////////////////////////////////////
// debug draw static waypoint list
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
//
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// returns an index to the nearest static waypoint
////////////////////////////////////////////////////////////
GetNearestStaticWaypoint(pos)
{
    // Revival 0.0.13:
    // Avoid repeating a full-map waypoint scan when this bot asks for the
    // nearest static waypoint again almost immediately from essentially the
    // same position. A meaningful move invalidates the cache.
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

////////////////////////////////////////////////////////////
// returns true if there is any waypoint closer to pos than wpIndex
////////////////////////////////////////////////////////////
AnyWaypointCloser(pos, wpIndex)
{
    // Revival 0.0.13:
    // This function is called repeatedly during normal travel. Reuse a result
    // for one 100ms window if both objective and current waypoint are unchanged.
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

////////////////////////////////////////////////////////////
// returns true if there is any waypoint closer to objPos than self.origin
////////////////////////////////////////////////////////////
AnyWaypointCloserToObjectiveThanMe(objPos)
{
  if(!isDefined(level.waypoints) || level.waypointCount == 0)
  {
    return false;
  }

  // 013p: PathToObjective llama a esta funcion en cada frame y recorria todos los waypoints
  // con Distance(). Ahora el resultado se reutiliza 300ms mientras el objetivo y el bot
  // casi no se hayan movido, y se compara con distancias al cuadrado.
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

////////////////////////////////////////////////////////////
// static waypoint follow goal, follows static waypoints
///////////////////////////////////////////////////////////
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
  }  

  //reset flank direction  
	self.flankSide = (randomIntRange(0,2) - 0.1) * randomFloatRange(0.2, 2.0);

  // Revival 0.0.25-test: local waypoint progress monitor.
  // This is intentionally separate from the old global BotReset watchdog.
  // It detects a bot that is animating/running but not actually getting closer
  // to the waypoint it is committed to.
  revivalProgressWp = -1;
  revivalProgressDist = 999999.0;
  revivalNoProgressTicks = 0;
  
  while(1)
  {

    //get waypoint nearest to ourselves  
    if(self.currentStaticWp == -1)
    {
//      print3d(self.origin + (0,0,40), "invalid WP", (1,0,0), 2);

      self.currentStaticWp = GetNearestStaticWaypoint(self.origin);
    }
    
    //get waypoint pos    
    tempWp = level.waypoints[self.currentStaticWp].origin;

    //prevent enemy facing
    if(self CanSeeTarget())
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
        
        line(self.origin+(moveDir*60.0), self.origin+(moveDir*-60.0), (0,1,0));
        
        if(trace["fraction"] < 1)
        {
          moveDir = trace["normal"];
          moveDir = (moveDir[0] * -1.0, moveDir[1] * -1.0, 0);

          line(trace["position"], trace["position"]+(trace["normal"]*100.0), (1,0,0));
          
        }
      }
      
      //face movement direction        
      self SetBotAngles(vectorToAngles(VectorNormalize(VectorSmooth(fwdDir, moveDir, 0.14))));
    }

    //clamp to xz plane    
    distToWp = Distance((tempWp[0], tempWp[1], self.origin[2]), self.origin);

    // Revival 0.0.25-test - non-teleporting stuck recovery.
    // A movement update counts as real progress only when the bot closes at least
    // ~6 units on the SAME waypoint. Small animation/collision jitter therefore
    // cannot keep a permanently blocked route alive forever.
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

      // About 1.2 seconds at this loop's 0.1s cadence. Recover before the old
      // ~2 second global BotReset watchdog has to intervene.
      if(revivalNoProgressTicks >= 12 && distToWp > (self.fMoveSpeed + 12.0))
      {
        failedWp = self.currentStaticWp;
        recoveryWp = -1;

        if(isDefined(self.previousStaticWp) && self.previousStaticWp >= 0 && self.previousStaticWp < level.waypointCount)
        {
          targetWpIdx = GetNearestStaticWaypoint(self.vObjectivePos);

          // Re-solve from the last confirmed graph node and heavily discourage
          // the hop that just failed. If it is the only valid route A* may still
          // use it, so authored dead-ends remain traversable.
          wait randomFloatRange(0.0, 0.025);
          recoveryWp = AStarSearch(self.previousStaticWp, targetWpIdx, -1, failedWp);
        }

        if(isDefined(recoveryWp) && recoveryWp >= 0 && recoveryWp < level.waypointCount && recoveryWp != failedWp)
        {
          self.currentStaticWp = recoveryWp;
          revivalProgressWp = recoveryWp;
          revivalProgressDist = Distance((level.waypoints[recoveryWp].origin[0], level.waypoints[recoveryWp].origin[1], self.origin[2]), self.origin);
          revivalNoProgressTicks = 0;

          // Immediately retarget movement; do not teleport/reset the bot.
          self BotMove(level.waypoints[recoveryWp].origin, 9.5);
        }
        else
        {
          // No safe alternate first hop was available. Let the normal goal
          // selector reacquire from the bot's real current position.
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
      // Climbing has its own movement implementation; do not classify its
      // deliberate pauses as a navigation stall.
      revivalProgressWp = self.currentStaticWp;
      revivalProgressDist = distToWp;
      revivalNoProgressTicks = 0;
    }
    
//    print3d(tempWp, self.name + " currentWP", (1,0,0), 2);
    //pick next waypoint or end
//    print3d(self.origin, "distToWp: " + distToWp, (1,0,0), 2);
    if(distToWp <= (self.fMoveSpeed+5.0))
    {
//      print3d(self.origin, self.name + " close enough", (1,0,0), 2);
      //if there isn't any waypoint that is closer than our current waypoint then end our goal
      if(!AnyWaypointCloser(self.vObjectivePos, self.currentStaticWp))
      {
        //fixme: should do a check to make sure that one of the child paths doesn't get us closer
        self.currentGoal = "none";
        self.currentStaticWp = -1;
        self.previousStaticWp = -1;
//        print3d(self.origin+(0,0,10), "NONECLOSER!!!", (1,0,0), 2);
        
        self notify("StaticWaypointFollowGoalComplete");
      }
      else
      {
//        print3d(self.origin + (0,0,10), self.name + " searching", (1,0,0), 2);

        //get waypoint nearest our target
        targetWpIdx = GetNearestStaticWaypoint(self.vObjectivePos);
        
        //store last static waypoint
        lastStaticWaypoint = self.currentStaticWp;
        
        //Find the next node through the authored child-link graph.
        //Revival 0.0.24-test: stagger searches slightly so groups of bots do not
        //all execute a large A* search in the same server frame.
        if(isDefined(self.revivalSpawnTime) && (gettime() - self.revivalSpawnTime) < 10000)
          wait randomFloatRange(0.0, 0.18);
        else
          wait randomFloatRange(0.0, 0.04);
        nextStaticWaypoint = self PezAI_NextWaypoint(self.currentStaticWp, targetWpIdx, self.previousStaticWp);
        self.previousStaticWp = self.currentStaticWp;
        self.currentStaticWp = nextStaticWaypoint;
        wait 0.01;
        //invalid waypoint, get outta here        
        if(!isdefined(self.currentStaticWp) || self.currentStaticWp == -1)
        {
          self.currentGoal = "none";
          self.currentStaticWp = -1;
          self.previousStaticWp = -1;
          self notify("StaticWaypointFollowGoalComplete");
        }
        
        tempWp = level.waypoints[self.currentStaticWp].origin;
        
        //move there


          //initiate climbing only if LAST WAS a climbing waypoint AND CURRENT IS ALSO.        
          if(lastStaticWaypoint != -1  && self.currentStaticWp != -1 && level.waypoints[self.currentStaticWp].type == "climb" && level.waypoints[lastStaticWaypoint].type == "climb")
          {
            tempWp = level.waypoints[self.currentStaticWp];
			self.stance = "climb";
            self.state = "climb";
            self.bClampToGround = false;
			self.bFaceNearestEnemy = false;
            self BotClimb(tempWp, 1.0); //climb
          }
          else
          {
            if(self.state == "climb" || self.stance == "climb")
            {
              self.stance = "stand";
            }
            
            if(self.bFaceNearestEnemy)
            {
              self BotMove(tempWp, self.botwalkspeed); //walk
            }
            else
            {
              self BotMove(tempWp, 12.5); //sprint
            }
          
            self.bClampToGround = true;
          }
         

      }
    }
    wait 0.1;
  }
}

///////////////////////////////////////////////////////////
// Initiates climbing
////////////////////////////////////////////////////////////
BotClimb(_vMoveTarget, _fMoveSpeed)
{
    self endon("killed_player");
    
    //cancel any previous moves
    self notify( "BotMovementComplete" );
	self endon("BotClimbComplete");
	
    _vMoveTarget.use = false;
	self.vMoveTarget = _vMoveTarget;
	self.fMoveSpeed =  _fMoveSpeed;
	self.fBaseMoveSpeed = self.fMoveSpeed;
	self.bFaceNearestEnemy = false;
	self setplayerangles(self.vMoveTarget.angles);
	self.attachmentMover = spawn("script_origin", self.origin);
    self linkto(self.attachmentMover);

    if(isdefined(self.bIsBot))
    {
        self.bClampToGround = false;
		self freezecontrols(false);
        self.bShooting = false;
        self.bThrowingGrenade = false;
        height = self.vMoveTarget.origin[2] - self.origin[2] - 10;

        destOrg = self.origin + (0.0, 0.0, height);
        moveTime = distance(self.origin, destOrg)/100;

        self SetAnim(self.weaponPrefix, "climb", "up");
        self.attachmentMover moveto(self.vMoveTarget.origin, moveTime, 0, 0);
		wait moveTime;
        self.attachmentMover unlink();
        self.attachmentMover delete();
		wait 0.01;
		self.state = "combat";
		self.fMoveSpeed =  4.5;
		self SetAnim(self.weaponPrefix, "stand", "walk");
		self freezecontrols(true);
		
    }
    self notify( "BotClimbComplete" );
	self.vMoveTarget.use = true;

	return;
}

////////////////////////////////////////////////////////////
// Returns the number of active bots currently committed to a waypoint.
// Used only as a soft junction cost; it does not create or skip links.
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Combat dodge selector that respects the waypoint author's graph.
// It scores only explicit children of wpIdx. Lower score wins.
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// AStarSearch, performs an astar search
///////////////////////////////////////////////////////////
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

    // PeZBOT 012p - Rapid-spawn death weighting.
    //
    // An ordinary death retains the existing death-heat values exactly.
    // A bot killed shortly after spawning contributes stronger temporary
    // team danger so subsequent bots are less willing to feed the same
    // recently lethal spawn exit. Existing 22-second heat decay remains
    // responsible for clearing the danger naturally.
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
  // Revival 0.0.24-test - Navigation Scaling / Route Diversity (se conserva todo el coste)
  //
  // 013p: misma busqueda A*, mismos costes y misma variacion por ruta que 0.0.24-0.0.29,
  // pero la lista Open usa arreglos paralelos (f, g, waypoint, primer salto) en lugar de
  // un spawnstruct por nodo, y el nodo elegido se saca intercambiandolo con el ultimo
  // (antes se desplazaba toda la lista). Las condiciones que no dependen del hijo
  // (equipo, sesgo de aparicion, guia humana) se evaluan una sola vez.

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

      // Route diversity is deliberately first-hop-only. The path remains an A*
      // route to the same goal; we merely make equally reasonable junction exits
      // less likely to collapse an entire group onto one lane.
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

////////////////////////////////////////////////////////////
// PQIsEmpty, returns true if empty
////////////////////////////////////////////////////////////
PQIsEmpty(Q, QSize)
{
  if(QSize <= 0)
  {
    return true;
  }
  
  return false;
}

////////////////////////////////////////////////////////////
// returns true if n exists in the pQ
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// returns true if n exists in the list
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Sets a bot's objective position
///////////////////////////////////////////////////////////
SetObjectivePos(pos)
{
  //FIXME: optimize
  dirToObjective = VectorNormalize(pos - self.origin);
  distToObj = distance(pos, self.origin); 
  
  if(isdefined(level.minDistToObj))
        minDistToObj = level.minDistToObj;
	else
	    minDistToObj = 200;
  //if a long way away from our objective, flank it
  if(distToObj >= minDistToObj)
  {
    flankDir = VectorCross((0,0,1), dirToObjective);
    
    //project position out along tangent by distance to target
    self.vObjectivePos = pos + ((flankDir * ((distToObj / minDistToObj) * minDistToObj)) * self.flankSide);
    
    //set to pos of nearest waypoint so that we dont try walk out of the level
    if(isDefined(level.waypoints) && level.waypointCount)
    {
      self.vObjectivePos = level.waypoints[GetNearestStaticWaypoint(self.vObjectivePos)].origin;
    }
  }  
  else
  {
    self.vObjectivePos = pos;
  }

}

////////////////////////////////////////////////////////////
//returns true if stunned
////////////////////////////////////////////////////////////
IsStunned()
{
  if(isdefined(self.concussionEndTime) && self.concussionEndTime > gettime())
  {
//    print3d(self.origin, "stunned", (1,0,0), 2);
    return true;
  }

  return false;
}

////////////////////////////////////////////////////////////
// cast a ray from start to end through smoke, return false if cant see
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
//
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
//
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
//
////////////////////////////////////////////////////////////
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

/*
   Calculate the intersection of a ray and a sphere
   The line segment is defined from start to end
   The sphere is of radius r and centered at spherePos
   There are potentially two points of intersection given by
   p = start + mu1 (end - start)
   p = start + mu2 (end - start)
   Return FALSE if the ray doesn't intersect the sphere.
*/
////////////////////////////////////////////////////////////
//
////////////////////////////////////////////////////////////
RaySphereIntersect(start, end, spherePos, radius)
{

   dp = end - start;
   a = dp[0] * dp[0] + dp[1] * dp[1] + dp[2] * dp[2];
   b = 2 * (dp[0] * (start[0] - spherePos[0]) + dp[1] * (start[1] - spherePos[1]) + dp[2] * (start[2] - spherePos[2]));
   c = spherePos[0] * spherePos[0] + spherePos[1] * spherePos[1] + spherePos[2] * spherePos[2];
   c += start[0] * start[0] + start[1] * start[1] + start[2] * start[2];
   c -= 2.0 * (spherePos[0] * start[0] + spherePos[1] * start[1] + spherePos[2] * start[2]);
   c -= radius * radius;
   bb4ac = b * b - 4.0 * a * c;
//   if(ABS(a) < 0.0001 || bb4ac < 0) 
   if(bb4ac < 0) 
   {
//      *mu1 = 0;
//      *mu2 = 0;
     return false;
   }

//   *mu1 = (-b + sqrt(bb4ac)) / (2 * a);
//   *mu2 = (-b - sqrt(bb4ac)) / (2 * a);

   return true;
}

////////////////////////////////////////////////////////////
// 
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// 
////////////////////////////////////////////////////////////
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

/////////////////////////////////////////////////////////////
// 
/////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////
// PeZBOT 013p - IA MEJORADA Y OPTIMIZACION DE CPU
//
// Todo lo nuevo vive en funciones PezAI_*. Interruptor general:
//   svr_pezbots_smart 1   -> IA mejorada (por defecto)
//   svr_pezbots_smart 0   -> comportamiento de 012p (solo con las optimizaciones de CPU)
// Radio de conocimiento (solo TDM/FFA):
//   svr_pezbots_awareness 2000 -> los bots solo "saben" donde estan los enemigos a menos de
//                                 ese radio (o los vistos por ellos / su equipo hace poco);
//                                 los demas se dedican a explorar. 0 = sin limite (como 012p).
//   svr_pezbots_retreat 1  -> los bots heridos que rompen contacto se esconden a curarse (0 = no)
////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////

////////////////////////////////////////////////////////////
// Lee los dvars una sola vez y los guarda en variables de level.
// Antes se leian con getdvar* en cada frame y para cada bot.
////////////////////////////////////////////////////////////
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

    // proteccion de aparicion: segundos sin recibir dano al reaparecer (0 = desactivada)
    spawnProt = getdvarFloat("svr_pezbots_spawnprotect");
    if(spawnProt < 0.0)
        spawnProt = 0.0;
    level.pezSpawnProtMs = int(spawnProt * 1000.0);
    level.pezSpawnProtBots = (getdvarInt("svr_pezbots_spawnprotect_bots") != 0);

    // detector de campers (ver PezCamp_Init)
    level.pezCampOn = (getdvarInt("svr_pezbots_camp") != 0);

    // en modo dev (edicion de waypoints) el editor se queda quieto a proposito
    if(isDefined(level.pezDevMode) && level.pezDevMode)
        level.pezCampOn = false;

    // svr_pezbots_camp_gametypes: vacio o "all" = todos los modos; si no, lista separada por espacios
    campModes = toLower(getdvar("svr_pezbots_camp_gametypes"));
    if(campModes != "" && campModes != "all")
    {
        if(!isSubStr(" " + campModes + " ", " " + toLower(getdvar("g_gametype")) + " "))
            level.pezCampOn = false;
    }

    campTime = getdvarFloat("svr_pezbots_camp_time");
    if(campTime < 5.0)
        campTime = 5.0;
    level.pezCampMs = int(campTime * 1000.0);

    campWarn = getdvarFloat("svr_pezbots_camp_warn");
    if(campWarn < 3.0)
        campWarn = 3.0;
    level.pezCampWarnMs = int(campWarn * 1000.0);

    campRadius = getdvarFloat("svr_pezbots_camp_radius");
    if(campRadius < 50.0)
        campRadius = 50.0;
    level.pezCampRadiusSq = campRadius * campRadius;
}

PezAI_ConfigWatcher()
{
    for(;;)
    {
        PezAI_RefreshConfig();
        wait 1.0;
    }
}

////////////////////////////////////////////////////////////
// Lista compartida de jugadores vivos (se refresca cada 0.1s).
// Evita que cada bot haga su propio getentarray() varias veces por segundo.
// Quien la use debe volver a comprobar sessionstate del jugador concreto.
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Estado de IA de cada bot (se llama al arrancar el hilo principal y al reaparecer)
////////////////////////////////////////////////////////////
PezAI_InitBotState()
{
    self.pezVisTime = [];
    self.pezVisRes = [];
    self.pezNextScan = 0;
    self.pezLastNoteTime = 0;

    self.pezAcqTarget = undefined;
    self.pezAcquireTime = 0;
    self.pezReactMs = 0;
    self.pezLastLosTime = 0;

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
    self.pezRetreatFrac = randomFloatRange(0.28, 0.45);
    self.pezNeverRetreat = (randomInt(100) < 20);
    self.pezLastHealth = self.health;
    self.pezLastHurtTime = 0;

    self.pezSepTick = 0;
    self.pezSepDir = (0,0,0);
    self.pezSepCount = 0;

    self.pezDomFlag = -1;
    self.pezDomNext = 0;

    self.pezWasDown = false;
}

////////////////////////////////////////////////////////////
// Se llama desde BotReset: borra solo lo transitorio
////////////////////////////////////////////////////////////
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
}

////////////////////////////////////////////////////////////
// Nueva vida. El hilo principal sobrevive a la muerte del bot, asi que
// lo que dependia del punto de aparicion se quedaba con el de la primera vida.
////////////////////////////////////////////////////////////
PezAI_OnRespawn()
{
    now = gettime();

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

    // si murio trepando una escalera no debe seguir en estado "climb"
    if(self.state == "climb")
    {
        self.state = "combat";
        self.bClampToGround = true;
    }

    self.flankSide = (randomIntRange(0,2) - 0.1) * 2.0;
    self.iShouldCrouch = randomIntRange(0,2);

    self PezAI_InitBotState();
}

////////////////////////////////////////////////////////////
// Jugadores a tener en cuenta como equipo (sin el propio bot)
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Cache de vision: el resultado de "puedo ver a p" vale 100ms.
// Antes cada hilo (bucle principal, hilos de ruta, apuntado) repetia trazas por su cuenta.
////////////////////////////////////////////////////////////
PezAI_PlayerVisible(p, now)
{
    if(!isDefined(self.pezVisTime))
    {
        self.pezVisTime = [];
        self.pezVisRes = [];
    }

    num = p getEntityNumber();

    if(isDefined(self.pezVisTime[num]) && (now - self.pezVisTime[num]) < 100)
    {
        return self.pezVisRes[num];
    }

    res = self PezAI_ComputeVisible(p);

    self.pezVisTime[num] = now;
    self.pezVisRes[num] = res;

    return res;
}

////////////////////////////////////////////////////////////
// Mismas reglas de vision que la CanSeeTarget original:
// cegado, "obviedad" del objetivo (distancia/movimiento/disparo), campo de vision,
// humo y linea de tiro. La obviedad se conserva tal cual: un francotirador humano
// quieto lejos de los bots sigue pasando desapercibido.
////////////////////////////////////////////////////////////
PezAI_ComputeVisible(p)
{
    if(p.sessionstate != "playing")
        return false;

    if(self maps\mp\_flashgrenades::isFlashbanged())
        return false;

    if(!(p IsBeingObvious(self)))
        return false;

    eyePos = self GetEyePos();
    targetEye = p GetEyePos();

    //si nadie le ha disparado al bot, el objetivo debe estar delante
    if(!self AttackedMe(p))
    {
        fwdDir = anglestoforward(self getplayerangles());
        dirToTarget = vectorNormalize(targetEye - eyePos);

        if(vectorDot(fwdDir, dirToTarget) <= 0.25)
            return false;
    }

    if(!SmokeTrace(eyePos, targetEye))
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

    if(CanDebugDraw())
    {
        line(eyePos, visTrace["position"], (1,0,0));
    }

    return false;
}

////////////////////////////////////////////////////////////
// CanSeeTarget con la IA mejorada.
// Diferencias con la original:
//  - la linea de vision se comprueba de verdad (cada 100ms) en lugar de una vez cada 3s
//  - sin vision directa, el bot solo "recuerda" al objetivo 1.8s (antes 3s) y apunta
//    al ultimo punto donde lo vio, no a su posicion real a traves de la pared
////////////////////////////////////////////////////////////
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

    if((now - self.fTargetMemory) < 1800 && isdefined(self.rememberedTarget) && self.rememberedTarget == tgt && self.rememberedTarget.sessionstate == "playing")
    {
        return true;
    }

    self.rememberedTarget = undefined;
    return false;
}

////////////////////////////////////////////////////////////
// Registra un avistamiento real: reaccion, ultimo punto visto y aviso al equipo
////////////////////////////////////////////////////////////
PezAI_NoteSighting(tgt, now)
{
    if(self.pezLastNoteTime == now)
        return;
    self.pezLastNoteTime = now;

    // adquisicion nueva (otro objetivo, o lo habia perdido mas de 1.2s)
    if(!isDefined(self.pezAcqTarget) || self.pezAcqTarget != tgt || (now - self.pezLastLosTime) > 1200)
    {
        self.pezAcqTarget = tgt;
        self.pezAcquireTime = now;

        react = randomIntRange(110, 230) + int((1.0 - level.pezSkill) * 450.0);
        if(self AttackedMe(tgt))
            react = int(react * 0.5);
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

////////////////////////////////////////////////////////////
// Posicion del ultimo enemigo avistado por algun companero (menos de 6s) o undefined
////////////////////////////////////////////////////////////
PezAI_GetTeamSightPos(now)
{
    if(level.pezIsDM || !isDefined(self.pers["team"]))
        return undefined;

    t = self.pers["team"];

    if(!isDefined(level.pezSightTime[t]))
        return undefined;

    if((now - level.pezSightTime[t]) > 6000)
        return undefined;

    return level.pezSightPos[t];
}

////////////////////////////////////////////////////////////
// Cache de CanSee(): 150ms
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Reaccion humana: no dispara hasta pasado su tiempo de reaccion tras ver al enemigo,
// y solo hace fuego de supresion un instante hacia donde lo vio por ultima vez.
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Hilo de percepcion/apuntado de cada bot (sustituye al bucle de TargetBestEnemy)
// - cada 0.05s: apuntado (barato, usa la vision en cache)
// - cada ~0.2s: seleccion de amenaza
////////////////////////////////////////////////////////////
PezAI_TargetTick()
{
    if(self.sessionstate != "playing")
        return;

    now = gettime();

    if(!isDefined(self.pezNextScan) || now >= self.pezNextScan || !isDefined(self.bestTarget))
    {
        interval = 200;
        if(isDefined(level.chopper))
            interval = 100;

        self.pezNextScan = now + interval + randomInt(60);
        self PezAI_ScanThreats(now);
    }

    if(isDefined(self.bFaceNearestEnemy) && self.bFaceNearestEnemy && isDefined(self.bestTarget) && !self IsStunned())
    {
        self PezAI_AimTick(now);
    }
}

////////////////////////////////////////////////////////////
// Seleccion de amenaza.
// Original: siempre el enemigo mas cercano en linea recta (aunque estuviera tras una pared).
// Ahora: entre los 6 mas cercanos se puntua y se prefiere al que realmente puede ver
// o al que le esta disparando, con un poco de inercia para no cambiar de objetivo continuamente.
////////////////////////////////////////////////////////////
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

    maxRange = 999999.0;
    if(isDefined(self.maxEngageRange))
        maxRange = self.maxEngageRange;

    best = undefined;
    bestScore = 999999999.0;
    anyVisible = false;

    for(c = 0; c < candN; c++)
    {
        p = candP[c];
        targetDist = Distance(self.origin, p.origin);
        score = targetDist;
        attacked = self AttackedMe(p);
        vis = false;

        if(targetDist <= maxRange)
            vis = self PezAI_PlayerVisible(p, now);

        if(vis)
        {
            score = score * 0.30;
            anyVisible = true;
        }
        else if(attacked)
        {
            score = score * 0.65;
        }

        if(isDefined(self.bestTarget) && p == self.bestTarget)
            score = score * 0.85;

        if(isDefined(p.health) && p.health < 45)
            score = score * 0.9;

        if(score < bestScore)
        {
            bestScore = score;
            best = p;
        }
    }

    self.bestTarget = best;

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

////////////////////////////////////////////////////////////
// Apuntado.
//  - giro rapido con errores grandes y fino con errores pequenos
//  - anticipa un poco el movimiento del objetivo
//  - sin vision directa apunta al ultimo punto visto (mas la deriva de su movimiento),
//    no a la posicion real del enemigo
//  - la dispersion crece con la distancia y es mayor en los primeros 0.8s de contacto
////////////////////////////////////////////////////////////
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
        spread = 1.0;
    }
    else
    {
        tgt = self.bestTarget;
        vis = self PezAI_PlayerVisible(tgt, now);

        // base: identica a la original (skill 1.0 = sin dispersion extra)
        spread = (1.0 - skill) * 5.0;

        if(vis)
        {
            targetPos = tgt GetTargetablePos();

            if(isDefined(tgt.pezDisp))
            {
                leadScale = 0.6 + (skill * 0.8);
                leadX = Clamp(-45.0, tgt.pezDisp[0] * leadScale, 45.0);
                leadY = Clamp(-45.0, tgt.pezDisp[1] * leadScale, 45.0);
                targetPos = targetPos + (leadX, leadY, 0);
            }

            spread = spread + 0.10 + (Distance(self.origin, tgt.origin) * 0.00025);

            if(isDefined(self.pezAcquireTime))
            {
                acq = now - self.pezAcquireTime;
                if(acq < 800)
                    spread = spread + (((800 - acq) / 800.0) * 1.0);
            }
        }
        else if(isDefined(self.pezLastSeenPos) && isDefined(self.pezLastSeenTime) && (now - self.pezLastSeenTime) < 4000)
        {
            elapsed = now - self.pezLastSeenTime;
            if(elapsed > 800)
                elapsed = 800;

            drift = (0,0,0);
            if(isDefined(self.pezLastSeenDisp))
                drift = self.pezLastSeenDisp * (elapsed / 100.0) * 0.6;

            targetPos = self.pezLastSeenPos + (0,0,48) + (drift[0], drift[1], 0);
            spread = spread + 1.2;
        }
        else
        {
            targetPos = tgt GetTargetablePos();
            spread = spread + 2.0;
        }
    }

    targetDirection = VectorNormalize(targetPos - eyePos);
    fwdDir = anglesToForward(self getplayerangles());
    dotToTarget = vectorDot(fwdDir, targetDirection);

    turnFactor = 0.18 + ((1.0 - dotToTarget) * 0.70);
    if(turnFactor > 0.6)
        turnFactor = 0.6;
    turnFactor = turnFactor * (0.75 + (0.25 * skill));

    angles = vectorToAngles(VectorNormalize(VectorSmooth(fwdDir, targetDirection, turnFactor)));

    if(spread > 0 && self.bShooting)
    {
        angles = (angles[0] + randomfloatrange(spread * -1.0, spread), angles[1] + randomfloatrange(spread * -1.0, spread), 0);
    }

    self SetBotAngles(angles);
}

////////////////////////////////////////////////////////////
// Persecucion del enemigo.
// Fija el objetivo (sin moverse). Devuelve true si habia un objetivo que fijar.
// Con la IA mejorada: la posicion se calcula con un poco de incertidumbre y se mantiene
// 0.5-2.4s (antes se recalculaba cada frame con la posicion exacta del enemigo), y en
// TDM/FFA los enemigos fuera del radio de conocimiento no atraen al bot.
////////////////////////////////////////////////////////////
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

    // SetObjectivePos (desvio de flanqueo + waypoint mas cercano) se recalculaba en cada frame.
    // Con la misma posicion de caza basta repetirlo cada 300ms, o antes si otro codigo cambio el objetivo.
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
        return self.pezHuntPos;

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

    // incertidumbre: crece con la distancia, desaparece si lo vi hace menos de 1.5s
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

////////////////////////////////////////////////////////////
// Retirada para curarse.
// Un bot con poca salud que acaba de ser herido busca un waypoint cercano oculto a la vista del
// enemigo y alejado de el, va hasta alli (disparando si lo tiene a la vista) y espera a curarse.
// Si el enemigo lo acorrala a menos de 230 unidades, pelea.
////////////////////////////////////////////////////////////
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
    frac = hp / maxHp;

    if(self.pezRetreating)
    {
        if(frac >= 0.8 || now > self.pezRetreatUntil)
            self PezAI_EndRetreat(now, 8000);
        return;
    }

    if(self.pezNeverRetreat || now < self.pezRetreatCooldown)
        return;

    if(frac > self.pezRetreatFrac)
        return;

    if((now - self.pezLastHurtTime) > 3500)
        return;

    // con un enemigo a la vista es mejor seguir peleando que correr a campo abierto:
    // solo se retira cuando ha roto el contacto visual (o le disparan desde donde no ve)
    if(isDefined(self.pezLastLosTime) && (now - self.pezLastLosTime) < 700)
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
        if(self IsFacingAtTarget(self.bestTarget) && self PezAI_CanFireNow())
            self thread ShootWeapon();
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

////////////////////////////////////////////////////////////
// Elige un waypoint de escondite: busqueda en anchura (3 saltos, 28 nodos como maximo)
// puntuando lejania de la amenaza, cercania al bot, poco trafico/muertes recientes y,
// sobre todo, que no tenga linea de vision desde la posicion del enemigo (7 trazas como maximo).
////////////////////////////////////////////////////////////
PezAI_PickHideWp()
{
    if(!isDefined(level.waypoints) || level.waypointCount <= 0)
        return -1;

    now = gettime();
    threat = undefined;

    if(isDefined(self.pezLastSeenPos) && (now - self.pezLastSeenTime) < 8000)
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

////////////////////////////////////////////////////////////
// Domination: reparte a los bots entre las banderas que no son de su equipo.
// Cada bandera ya "ocupada" por companeros suma 450 unidades de distancia virtual
// y la bandera actual resta 150 para que no cambien de objetivo constantemente.
////////////////////////////////////////////////////////////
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

////////////////////////////////////////////////////////////
// Rejilla espacial de waypoints (celdas de 384 unidades).
// GetNearestStaticWaypoint recorria TODOS los waypoints en cada llamada.
// La busqueda es exacta: se examinan anillos de celdas hasta que ningun waypoint
// de un anillo posterior pueda estar mas cerca que el mejor encontrado.
// Si no es concluyente devuelve -1 y el llamador hace el barrido lineal de siempre.
// En modo dev (editor de waypoints) no se usa porque los waypoints cambian en vivo.
////////////////////////////////////////////////////////////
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

        // ningun waypoint de un anillo posterior puede estar mas cerca que ring*cellSize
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

////////////////////////////////////////////////////////////
// Siguiente waypoint de la ruta.
// Cada vez que el bot llegaba a un waypoint se lanzaba un A* completo. En un nodo de
// "pasillo" (un solo enlace, o dos si uno es de donde viene) no hay eleccion real: se
// reutiliza el camino calculado en la ultima busqueda. En los cruces se vuelve a buscar,
// de modo que la variacion de rutas, el trafico y el calor de muertes funcionan igual.
////////////////////////////////////////////////////////////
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

// 013p: cuerpo original de TargetBestEnemy (una pasada). Se usa con svr_pezbots_smart 0.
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
			        tempDist = DistanceSquared(self.origin, player.origin);

                    // Revival 0.0.6:
                    // Cache candidate threat/visibility for this scan pass instead
                    // of recomputing the same checks multiple times.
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
	                        skillBias = 2.0 + ((gettime() - self.fTargetMemory) / 3000) * 10.0;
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
   disparando con un rifle de francotirador.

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
    // --- Proteccion de aparicion (ver PezAI_SpawnProtInit) ---
    // 1) Si la victima acaba de reaparecer, el golpe se ignora: ni dano, ni
    //    retroceso, ni marcador de impacto para el atacante.
    if(self PezAI_SpawnProtBlocks(sMeansOfDeath))
        return;

    // 2) Si el atacante sigue protegido al reaparecer, tampoco puede hacer
    //    dano a otros jugadores hasta que termine su proteccion.
    if(isDefined(eAttacker) && isPlayer(eAttacker) && eAttacker != self && eAttacker PezAI_SpawnProtBlocks(sMeansOfDeath))
        return;

    if (IsHumanPlayer(eAttacker) && isDefined(sWeapon) && IsHumanSniperWeapon(sWeapon))
    {
        iDamage = 1000;
    }

    if (isDefined(level.origCallbackPlayerDamage))
        self [[level.origCallbackPlayerDamage]](eInflictor, eAttacker, iDamage, iDFlags, sMeansOfDeath, sWeapon, vPoint, vDir, sHitLoc, timeOffset);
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
   de francotirador de Call of Duty 4 (incluyendo variantes con mira ACOG).

 Parametros:
   - weapon : String con el nombre interno del arma (ej. "m40a3_mp",
              "remington700_acog_mp").

 Retorno:
   - true  : Si el arma es un francotirador valido.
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

    if (isSubStr(weapon, "m40a3") || isSubStr(weapon, "remington700") ||
        isSubStr(weapon, "barrett") || isSubStr(weapon, "dragunov") ||
        isSubStr(weapon, "m21"))
        return true;

    return false;
}

/*
===============================================================================
 Funcion: HasHumanSniperInInventory(player)
 Proposito:
   Comprueba si el jugador humano eligio y porta un rifle de francotirador
   dentro de su lista de armas primarias.

 Parametros:
   - player : Entidad del jugador humano a inspeccionar.

 Retorno:
   - true  : Si al menos una de sus armas primarias es un rifle sniper.
   - false : Si no posee rifles de francotirador en su equipamiento.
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
   que eligieron sniper y lo tienen activo en la mano.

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
            // Primera pasada: evaluar estado de cada jugador y detectar si algun humano empuna sniper
            for (i = 0; i < level.players.size; i++)
            {
                player = level.players[i];
                if (!isDefined(player))
                    continue;

                // Garantizar que los bots jamas tengan los perks que leen estos DVARs
                if (!IsHumanPlayer(player))
                {
                    if (player hasPerk("specialty_bulletaccuracy"))
                        player unsetPerk("specialty_bulletaccuracy");
                    if (player hasPerk("specialty_fastreload"))
                        player unsetPerk("specialty_fastreload");
                    continue;
                }

                // Si el humano murio o esta en espectador, limpiar estado y restaurar valores base
                if (!isDefined(player.sessionstate) || player.sessionstate != "playing")
                {
                    player setMoveSpeedScale(1.0);
                    player ClearTempSniperPerks();
                    player DisableSniperHandPerks(false);
                    player SetHumanSniperClientDvars(false);
                    continue;
                }

                hasSniperEquipped = HasHumanSniperInInventory(player);
                currentWeap = player getCurrentWeapon();
                holdingSniper = (hasSniperEquipped && IsHumanSniperWeapon(currentWeap));

                // 1. MOVILIDAD: aplica mientras el humano lleve elegido el sniper en su clase
                if (hasSniperEquipped)
                {
                    player setMoveSpeedScale(1.4);
                    player ApplyTempSniperPerk("specialty_longersprint");
                }
                else
                {
                    player setMoveSpeedScale(1.0);
                    player RemoveSingleTempSniperPerk("specialty_longersprint");
                }

                // 2. PRECISION Y RECARGA DE SNIPER: aplica SOLO con el rifle sniper en la mano
                if (holdingSniper)
                {
                    anyHumanHoldingSniper = true;
                    player ApplyTempSniperPerk("specialty_bulletpenetration");
                    player ApplyTempSniperPerk("specialty_holdbreath");
                    player EnableSniperHandPerks();
                    player SetHumanSniperClientDvars(true);
                }
                else
                {
                    player RemoveSingleTempSniperPerk("specialty_bulletpenetration");
                    player RemoveSingleTempSniperPerk("specialty_holdbreath");
                    player DisableSniperHandPerks(true);
                    player SetHumanSniperClientDvars(false);
                }
            }

            // Actualizar DVARs globales del servidor solo cuando cambia el estado
            if (anyHumanHoldingSniper && !sniperDvarsActive)
            {
                setDvar("perk_weapSpreadMultiplier", "0.001");
                setDvar("perk_weapReloadMultiplier", "0.35");
                sniperDvarsActive = true;
            }
            else if (!anyHumanHoldingSniper && sniperDvarsActive)
            {
                setDvar("perk_weapSpreadMultiplier", "0.65");
                setDvar("perk_weapReloadMultiplier", "0.5");
                sniperDvarsActive = false;

                // Restaurar perks nativos si algun humano sin sniper los tenia suspendidos
                for (i = 0; i < level.players.size; i++)
                {
                    player = level.players[i];
                    if (IsHumanPlayer(player) && isDefined(player.sessionstate) && player.sessionstate == "playing")
                    {
                        player RestoreSuspendedNativeSniperPerks();
                    }
                }
            }
        }

        wait 0.05;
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
        self.sniperClientDvarActive = true;
    }
    else if (!enable && self.sniperClientDvarActive)
    {
        self setClientDvar("perk_weapSpreadMultiplier", "0.65");
        self setClientDvar("perk_weapReloadMultiplier", "0.5");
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

    for(;;)
    {
        self waittill("spawned_player");
        self PezAI_SpawnProtOnSpawn();
    }
}

// Se llama justo al reaparecer: fija hasta cuando dura la proteccion.
PezAI_SpawnProtOnSpawn()
{
    self.pezSpawnProtUntil = 0;

    if(!isDefined(level.pezSpawnProtMs) || level.pezSpawnProtMs <= 0)
        return;

    // primera aparicion de la ronda: todos estan congelados en el prematch
    if(isDefined(level.inPrematchPeriod) && level.inPrematchPeriod)
        return;

    // bots opcionales (svr_pezbots_spawnprotect_bots 0 = solo humanos)
    if(!IsHumanPlayer(self) && isDefined(level.pezSpawnProtBots) && !level.pezSpawnProtBots)
        return;

    self.pezSpawnProtUntil = gettime() + level.pezSpawnProtMs;
    self thread PezAI_SpawnProtBlink();
    if(IsHumanPlayer(self))
    {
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

    while(isDefined(self.pezSpawnProtUntil) && gettime() < self.pezSpawnProtUntil && isDefined(self.sessionstate) && self.sessionstate == "playing" && isAlive(self))
        wait 0.1;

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

// Impide que un jugador humano lance granadas (frag, flash, humo, aturdidora)
// mientras dura su proteccion de aparicion, vaciando temporalmente su municion
// de granadas y restaurandola al terminar la proteccion.
PezAI_SpawnProtBlockGrenades()
{
    self endon("disconnect");
    self notify("pez_spawnprot_grenades_end");
    self endon("pez_spawnprot_grenades_end");

    if(!IsHumanPlayer(self))
        return;

    wait 0.05;

    savedWeapons = [];
    savedClip = [];
    savedStock = [];

    while(isDefined(self.pezSpawnProtUntil) && gettime() < self.pezSpawnProtUntil && isDefined(self.sessionstate) && self.sessionstate == "playing" && isAlive(self))
    {
        weapons = self getWeaponsList();
        for(i = 0; i < weapons.size; i++)
        {
            w = weapons[i];
            if(w == "frag_grenade_mp" || w == "flash_grenade_mp" || w == "smoke_grenade_mp" || w == "concussion_grenade_mp" || isSubStr(w, "grenade_mp"))
            {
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
                    }

                    self setWeaponAmmoClip(w, 0);
                    self setWeaponAmmoStock(w, 0);
                }
            }
        }

        wait 0.05;
    }

    if(isDefined(self) && isPlayer(self) && isDefined(self.sessionstate) && self.sessionstate == "playing" && isAlive(self))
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


/*
===============================================================================
 DETECTOR DE CAMPERS (anti-camper troll)  -  by KenoLiebre

 Proposito:
   Detectar a los jugadores HUMANOS que se quedan demasiado tiempo en la misma
   zona y trolearlos: primero reciben un aviso con humor y una cuenta atras
   para que se muevan; si no lo hacen, pierden TODAS sus armas hasta que
   mueran y reaparezcan.

 Quien esta vigilado:
   - Solo jugadores humanos (los bots nunca).
   - Solo humanos SIN francotirador: quien lleva un sniper en su clase (o lo
     recoge del suelo) puede campear tranquilo. Se reutilizan IsHumanPlayer()
     y HasHumanSniperInInventory() del bloque de snipers, sin tocarlos.

 Funcionamiento (un hilo por jugador y por vida: PezCamp_Life):
   1. Cada 0.25s se compara la posicion del jugador con una zona de
      referencia de radio svr_pezbots_camp_radius.
   2. Si sale de esa zona, la referencia se mueve a su nueva posicion y el
      reloj vuelve a cero. Si se queda dentro svr_pezbots_camp_time segundos,
      se le considera camper.
   3. AVISO: en su HUD aparece la firma del programador, un mensaje troll al
      azar y una cuenta atras de svr_pezbots_camp_warn segundos (el contador
      parpadea y pita en los ultimos 3).
        - Si sale de la zona antes de llegar a 0, el aviso se cancela.
        - Si no, se le quitan TODAS las armas (takeAllWeapons) y se anuncia
          a todo el servidor. Si recoge un arma del suelo, se la vuelven a
          quitar. Recupera su equipo al reaparecer (nueva vida).

 El tiempo NO corre (la zona se reinicia) durante el prematch, mientras
 planta o desactiva la bomba, mientras lleva un francotirador, si el detector
 esta apagado y en modo dev (edicion de waypoints).

 Dvars (se pueden cambiar en caliente: PezAI_ConfigWatcher los relee cada 1s):
   svr_pezbots_camp            1    1 = activo, 0 = desactivado
   svr_pezbots_camp_time       20   segundos en la misma zona antes del aviso
   svr_pezbots_camp_warn       10   segundos para moverse antes de desarmarlo
   svr_pezbots_camp_radius     300  radio (unidades) de la "misma zona"
   svr_pezbots_camp_gametypes       vacio = todos los modos; o lista, ej: "war dm"

 Nota: los textos van sin tildes ni enie a proposito (el archivo es ASCII puro
 y CoD4 muestra mal los caracteres UTF-8 de los scripts).
===============================================================================
*/

// Textos del HUD. Deben precachearse al cargar el mapa (se llama desde init()).
// Se usan referencias localizadas (&"...") + setText para no gastar
// config-strings en tiempo de ejecucion.
PezCamp_Precache()
{
    level.pezCampHeader = &"-- Detector de Campers by KenoLiebre --";
    level.pezCampTimerLabel = &"Muevete o te dejo sin armas en: ";

    level.pezCampMsgs = [];
    level.pezCampMsgs[0] = &"Echaste raices? Aqui no se cultivan tomates!";
    level.pezCampMsgs[1] = &"Tanto quieto y el mapa ya te cobra alquiler!";
    level.pezCampMsgs[2] = &"Esperas el bus? Aqui no pasa ninguno!";
    level.pezCampMsgs[3] = &"Eres la estatua mas realista del servidor!";
    level.pezCampMsgs[4] = &"Detectada planta de interior: a caminar!";
    level.pezCampMsgs[5] = &"Hasta los arbustos se mueven mas que tu!";
    level.pezCampMsgs[6] = &"Campear es de tortugas. Saca las patitas!";

    precacheString(level.pezCampHeader);
    precacheString(level.pezCampTimerLabel);

    for(i = 0; i < level.pezCampMsgs.size; i++)
        precacheString(level.pezCampMsgs[i]);
}

// Engancha a todos los jugadores: los que ya estaban y los que se conecten
// despues (los bots tambien disparan "connected"; se descartan en PezCamp_Life).
PezCamp_Init()
{
    players = getentarray("player", "classname");
    for(i = 0; i < players.size; i++)
        players[i] thread PezCamp_Watch();

    for(;;)
    {
        level waittill("connected", player);
        player thread PezCamp_Watch();
    }
}

// Un vigilante por jugador: arranca un hilo nuevo en cada reaparicion.
PezCamp_Watch()
{
    self endon("disconnect");

    // evita duplicar el vigilante si el jugador se detecta por las dos vias
    if(isDefined(self.pezCampWatching))
        return;
    self.pezCampWatching = true;

    // por si el script arranca con el jugador ya en juego
    if(isDefined(self.sessionstate) && self.sessionstate == "playing" && isAlive(self))
        self thread PezCamp_Life();

    for(;;)
    {
        self waittill("spawned_player");
        self thread PezCamp_Life();
    }
}

// Vigila una vida del jugador. Termina al morir, al acabar la partida,
// al castigarlo o cuando aparece una vida nueva (pez_camp_end).
PezCamp_Life()
{
    self endon("disconnect");
    self notify("pez_camp_end");
    self endon("pez_camp_end");

    // por si quedo un aviso colgado de la vida anterior
    self PezCamp_ClearHud();

    // el flag de bot se pone despues del "connected", por eso se comprueba aqui
    if(!IsHumanPlayer(self))
        return;

    anchor = undefined;     // centro de la zona actual
    anchorTime = 0;         // desde cuando esta en esa zona
    warnUntil = 0;          // 0 = sin aviso; si no, momento en que se le desarma
    lastBeep = -1;
    pulse = false;

    for(;;)
    {
        wait 0.25;

        if(!isDefined(self.sessionstate) || self.sessionstate != "playing" || !isAlive(self))
            break;

        if(isDefined(level.gameEnded) && level.gameEnded)
            break;

        // detector apagado, prematch o jugador exento: no se cuenta nada
        if(!isDefined(level.pezCampOn) || !level.pezCampOn || (isDefined(level.inPrematchPeriod) && level.inPrematchPeriod) || self PezCamp_IsExempt())
        {
            if(warnUntil > 0)
                self PezCamp_ClearHud();

            anchor = undefined;
            warnUntil = 0;
            continue;
        }

        now = gettime();
        pos = self.origin;

        // primera lectura o salio de la zona: nueva zona y el reloj vuelve a cero
        if(!isDefined(anchor) || distanceSquared(pos, anchor) > level.pezCampRadiusSq)
        {
            if(warnUntil > 0)
            {
                self PezCamp_ClearHud();
                self iPrintLn("^2Asi me gusta, a moverse! ^7Aviso cancelado.");
            }

            anchor = pos;
            anchorTime = now;
            warnUntil = 0;
            continue;
        }

        // sigue en la misma zona pero todavia no es camper
        if(warnUntil == 0)
        {
            if(now - anchorTime >= level.pezCampMs)
            {
                warnUntil = now + level.pezCampWarnMs;
                lastBeep = -1;
                self PezCamp_ShowHud(level.pezCampWarnMs);
                self playLocalSound("MP_hit_alert");
            }

            continue;
        }

        // se acabo el tiempo para moverse: castigo
        if(now >= warnUntil)
        {
            self PezCamp_Punish();
            break;
        }

        // aviso en curso: parpadeo del contador y un pitido a 3, 2 y 1 segundos del final
        remaining = warnUntil - now;
        urgent = (remaining <= 3000);

        pulse = !pulse;
        self PezCamp_HudPulse(pulse, urgent);

        if(urgent)
        {
            // segundos que faltan redondeados hacia arriba (3000ms -> 3, 2999ms -> 3, 2000ms -> 2...)
            sec = int((remaining + 999) / 1000.0);
            if(sec != lastBeep)
            {
                lastBeep = sec;
                self playLocalSound("MP_hit_alert");
            }
        }
    }

    self PezCamp_ClearHud();
}

// true si este jugador no debe contar como camper en este momento.
PezCamp_IsExempt()
{
    // los humanos con francotirador en su equipo pueden campear
    if(HasHumanSniperInInventory(self))
        return true;

    // plantando o desactivando la bomba (Buscar y Destruir / Sabotaje)
    if(isDefined(self.isPlanting) && self.isPlanting)
        return true;

    if(isDefined(self.isDefusing) && self.isDefusing)
        return true;

    return false;
}

// Castigo: le quita todas las armas y lo anuncia a todo el servidor.
// Se queda aqui (vigilando que siga sin armas) hasta que el jugador muera o
// termine la partida; al reaparecer recibe su equipo normal.
PezCamp_Punish()
{
    self PezCamp_ClearHud();
    self takeAllWeapons();

    iprintln("^3" + self.name + " ^7fue desarmado por campear! ^3(Anti-Camper by KenoLiebre)");
    self iPrintLnBold("^1Te quedaste sin armas por campear! ^7- ^3KenoLiebre");

    for(;;)
    {
        wait 0.25;

        if(!isDefined(self.sessionstate) || self.sessionstate != "playing" || !isAlive(self))
            break;

        if(isDefined(level.gameEnded) && level.gameEnded)
            break;

        // si recoge un arma del suelo, se la quitan otra vez
        weapons = self getWeaponsList();
        if(isDefined(weapons) && weapons.size > 0)
            self takeAllWeapons();
    }
}

// Crea las tres lineas del aviso: firma del programador, mensaje troll al azar
// y cuenta atras. Se guardan en self.pezCampHud para poder destruirlas luego.
PezCamp_ShowHud(warnMs)
{
    self PezCamp_ClearHud();

    hud = [];

    // linea 1: firma del programador
    hud[0] = self PezCamp_NewHudLine(-112, 1.1, (1.0, 0.5, 0.1));
    hud[0] setText(level.pezCampHeader);

    // linea 2: mensaje troll al azar
    hud[1] = self PezCamp_NewHudLine(-92, 1.5, (1.0, 0.95, 0.3));
    hud[1] setText(level.pezCampMsgs[randomInt(level.pezCampMsgs.size)]);

    // linea 3: cuenta atras (el texto fijo va en la label, igual que la proteccion de aparicion)
    hud[2] = self PezCamp_NewHudLine(-66, 1.7, (1.0, 0.45, 0.1));
    hud[2].label = level.pezCampTimerLabel;
    hud[2] setTenthsTimer(warnMs / 1000.0);

    self.pezCampHud = hud;
}

// Una linea de texto centrada en pantalla, por encima de la mira.
PezCamp_NewHudLine(lineY, lineScale, lineColor)
{
    hud = newClientHudElem(self);
    hud.horzAlign = "center";
    hud.vertAlign = "middle";
    hud.alignX = "center";
    hud.alignY = "middle";
    hud.x = 0;
    hud.y = lineY;
    hud.font = "objective";
    hud.fontScale = lineScale;
    hud.color = lineColor;
    hud.alpha = 1.0;
    hud.hideWhenInMenu = true;

    return hud;
}

// Parpadeo del contador; en los ultimos segundos se pone rojo.
PezCamp_HudPulse(on, urgent)
{
    if(!isDefined(self.pezCampHud))
        return;

    timerHud = self.pezCampHud[2];
    if(!isDefined(timerHud))
        return;

    if(on)
        timerHud.alpha = 1.0;
    else
        timerHud.alpha = 0.45;

    if(urgent)
        timerHud.color = (1.0, 0.1, 0.1);
}

// Destruye el aviso si existe (se puede llamar siempre sin comprobar nada).
PezCamp_ClearHud()
{
    if(!isDefined(self.pezCampHud))
        return;

    for(i = 0; i < self.pezCampHud.size; i++)
    {
        h = self.pezCampHud[i];
        if(isDefined(h))
            h destroy();
    }

    self.pezCampHud = undefined;
}

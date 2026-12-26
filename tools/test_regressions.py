"""Run route/wanted/settings regressions outside GMod: python tools/test_regressions.py (requires lupa)."""
import hashlib
import json
from pathlib import Path

from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1] / 'lua/background_npcs_core'


def realm(server):
    lua = LuaRuntime(unpack_returned_tuples=True)

    def to_json(value):
        def convert(v):
            if not hasattr(v, 'items'):
                return v
            items = dict(v.items())
            if items and set(items) == set(range(1, len(items) + 1)):
                # Reproduce the observed engine truncation of wide numeric JSON arrays.
                return [convert(items[i]) for i in range(1, min(len(items), 15000) + 1)]
            return {str(k): convert(x) for k, x in items.items()}
        return json.dumps(convert(value))

    lua.globals().sha256 = lambda s: hashlib.sha256(s.encode()).hexdigest()
    lua.globals().json_encode = to_json
    def from_json(s, ignore_limits=False):
        value = json.loads(s)

        def keys(v):
            if isinstance(v, dict):
                return len(v) + sum(keys(x) for x in v.values())
            if isinstance(v, list):
                return len(v) + sum(keys(x) for x in v)
            return 0

        if not ignore_limits and keys(value) > 15000:
            raise ValueError('engine JSON key limit exceeded')
        return lua.table_from(value, recursive=True)

    lua.globals().json_decode = from_json
    lua.globals().SERVER = server
    lua.globals().CLIENT = not server
    lua.execute('''
        bit = require('bit')
        function istable(v) return type(v) == 'table' end
        function isstring(v) return type(v) == 'string' end
        function isnumber(v) return type(v) == 'number' end
        function isfunction(v) return type(v) == 'function' end
        local vec = {}; vec.__index = vec
        function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0}, vec) end
        function isvector(v) return getmetatable(v) == vec end
        function vec:DistToSqr(b) return (self.x-b.x)^2+(self.y-b.y)^2+(self.z-b.z)^2 end
        function vec:Distance(b) return math.sqrt(self:DistToSqr(b)) end
        function vec.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
        function vec.__eq(a,b) return a.x==b.x and a.y==b.y and a.z==b.z end
        math.Round = function(n,d) local s=10^(d or 0); return math.floor(n*s+0.5)/s end
        now=100; function CurTime() return now end; RealTime=CurTime
        function IsValid(v) return type(v)=='table' and v.valid == true end
        FCVAR_NONE=0; FCVAR_ARCHIVE=1; NOTIFY_ERROR=1; NOTIFY_GENERIC=0
        MASK_NPCWORLDSTATIC=1
        DMG_CRUSH=1; DMG_VEHICLE=16; DMG_BLAST=64; DMG_BULLET=2; DMG_BUCKSHOT=536870912
        cv={}; changes={}; received={}; sent={}; commands={}; hooks={}; timers={}; tests={}; files={}
        function setcv(name,value)
            local c=GetConVar(name); local old=c.value; c.value=tostring(value)
            if old~=c.value then for _,f in pairs(changes[name] or {}) do f(name,old,c.value) end end
        end
        function CreateConVar(name,default)
            if cv[name] then return cv[name] end
            local c={value=tostring(default)}; cv[name]=c
            function c:GetString() return self.value end
            function c:GetFloat() return tonumber(self.value) end
            function c:GetInt() return math.floor(tonumber(self.value)) end
            function c:GetBool() return self:GetFloat()~=0 end
            return c
        end
        function GetConVar(name) return cv[name] or CreateConVar(name,30) end
        RunConsoleCommand=setcv
        cvars={AddChangeCallback=function(name,f,id) changes[name]=changes[name] or {}; changes[name][id]=f end}
        concommand={Add=function(name,f) commands[name]=f end, GetTable=function() return commands end}
        hook={Add=function(name,id,f) hooks[name]=hooks[name] or {}; hooks[name][id]=f end,
            Remove=function(name,id) if hooks[name] then hooks[name][id]=nil end end,
            Run=function(name,...) for _,f in pairs(hooks[name] or {}) do local v=f(...); if v~=nil then return v end end end}
        timer={Create=function(name,_,__,f) timers[name]=f end, Simple=function(_,f) timers[#timers+1]=f end}
        game={GetMap=function() return 'gm_test' end}
        util={SHA256=sha256, TableToJSON=json_encode, JSONToTable=function(s,ignore) local ok,v=pcall(json_decode,s,ignore); if ok then return v end end,
            Compress=function(s) return s end, Decompress=function(s) return s end,
            Base64Encode=function(s) return s end, Base64Decode=function(s) return s end,
            TraceLine=function() return {Hit=false} end}
        string.GetExtensionFromFilename=function(s) return s:match('%.([^.]*)$') end
        string.GetPathFromFilename=function(s) return s:match('^(.*[/])') or '' end
        string.Trim=function(s) return s:match('^%s*(.-)%s*$') end
        function table.Count(t) local n=0; for _ in pairs(t) do n=n+1 end; return n end
        function SortedPairs(t)
            local keys={}
            for key in pairs(t) do keys[#keys+1]=key end
            table.sort(keys)
            local i=0
            return function()
                i=i+1
                local key=keys[i]
                if key then return key,t[key] end
            end
        end
        function table.Copy(value,seen)
            if not istable(value) or isvector(value) then return value end
            seen=seen or {}; if seen[value] then return seen[value] end
            local copy={}; seen[value]=copy
            for k,v in pairs(value) do copy[k]=table.Copy(v,seen) end
            return copy
        end
        file={Exists=function(p) return files[p]~=nil end, Size=function(p) return #(files[p] or '') end,
            Read=function(p) return files[p] end, Write=function(p,v) files[p]=v end, CreateDir=function() end}
        file.Find=function(pattern)
            local dir=pattern:sub(1,-2); local result={}
            for path in pairs(files) do
                if path:sub(1,#dir)==dir and not path:sub(#dir+1):find('/',1,true) then
                    result[#result+1]=path:sub(#dir+1)
                end
            end
            return result,{}
        end
        player={GetHumans=function() return {} end}
        local modules={}
        list={Set=function(_,name,v) modules[name]=v end}
        admin={valid=true, IsAdmin=function() return true end, IsSuperAdmin=function() return false end,
            ChatPrint=function() end}
        function LocalPlayer() return admin end
        notification={AddLegacy=function() end}; surface={PlaySound=function() end}
        function MsgN() end
        bgNPC={Net={Receive=function(n,f,opts) received[n]={f=f,opts=opts} end,
            Send=function(...) sent[#sent+1]={...} end, SendToServer=function(...) sent[#sent+1]={...} end},
            Notice={Watch=function() end}, Test={Add=function(n,f) tests[n]=f end},
            Util={Log=function() end, Warning=function() end, Notify=function() end, Lang=function(t) return t.default end},
            Tasks={Budget=function() end}, Commands={list={}, Register=function(n,v)
                commands[n]=v.server or function() end; bgNPC.Commands.list[n]=v
            end},
            Modules={Get=function(n) return modules[n] end},
            Table={HasWhere=function(t,f) for k,v in pairs(t) do if f(k,v) then return true end end return false end},
            Combat={IsIgnored=function() return false end,IsInCombatRadius=function() return false end,CanPoliceUseStunstick=function() return true end,EquipActor=function() end,ResetPoliceThreat=function() end}, cfg={wanted={levels={5,5,10,10,15}}},
            Statistics={GetSum=function() return 0 end, Reset=function() end},
            Actors={Get=function() end, GetAll=function() return {} end, GetByTeam=function() return {} end},
            Doors={held={},Desperate=function() return false end,Find=function() end,Blocker=function() end},
            Vision={AnyActorSees=function() return true end, HasLineOfSight=function() return true end},
            Modes={IsPeaceful=function() return false end}}
        modules.player_arrest={RemoveTarget=function() end, CanArrest=function() return false end,
            IsProtected=function() return false end}
        modules.team_parent={HasParent=function() return false end}
    ''')
    return lua


def translate_continue(source, loop):
    """Translate one named GLua loop for LuaJIT, keeping locals inside its body."""
    start = source.index(loop + '\n') + len(loop)
    indent = loop[:len(loop) - len(loop.lstrip())]
    end = source.index('\n' + indent + 'end', start)
    body = source[start:end].replace('continue', 'goto next_item')
    return source[:start] + ' do' + body + '\n' + indent + 'end ::next_item::' + source[end:]


def luajit_source(path):
    source = (ROOT / path).read_text(encoding='utf-8-sig')
    loops = {
        'systems/sv_conflict_allies.lua': [
            '  for _, actor in ipairs(Actors.GetInRadius(ply:GetPos(), 2500)) do',
            '    for i = #actors, 1, -1 do', '      for _, threat in ipairs(threats) do',
            '  for ply, allies in pairs(alliances) do',
        ],
        'systems/sv_police_cover.lua': ['  for _, officer in ipairs(Actors.GetInRadius(origin, 1200)) do'],
        'brain/fsm/states/sv_sit_to_chair.lua': ['  for _, ent in ipairs(entities) do'],
        'spawner/sv_actor_remover.lua': ['  for i = 1, actors_count do', '  while true do'],
        'spawner/sv_spawner.lua': ['  for i = 1, points_count do'],
        'actor/events/sv_enemy_events.lua': ['  for i = 1, #actors do'],
        'spawner/sv_dv_remover.lua': ['  for i = count, 1, -1 do'],
        'nav/io/sv_map_save.lua': ['  for key, path in SortedPairs(Paths(game.GetMap())) do'],
        'modules/dv/sv_vehicle_traffic.lua': ['  for _, other in ipairs(ents.FindInSphere(center, car:BoundingRadius() + 16)) do'],
        'actor/events/sv_damage_reaction.lua': ['  for actor, npc in pairs(witnesses) do', '  for i = 1, #actors do'],
        'systems/sv_enemy_sharing.lua': ['  for i = 1, source.enemies_count do', '      for _, enemy in ipairs(enemies) do',
                                        '      for i = 1, scared.enemies_count do'],
    }
    for loop in loops.get(path, ()):
        source = translate_continue(source, loop)
    return source


def load(lua, *paths):
    for path in paths:
        lua.execute(luajit_source(path), name=path)


# Inspector snapshots/history/camera are covered by test_actor_debug.py. The roster is on demand.
roster = realm(True)
roster.execute("""
    bgNPC.DebugInspector={selections={},Selected=function() return true end}
    bgNPC.Brain={Resolve=function() return 'fsm' end}
    local npc={valid=true,GetPos=function() return Vector(100,0,0) end,GetAngles=function() return {} end,
        OBBMins=function() return Vector(-16,-16,0) end,OBBMaxs=function() return Vector(16,16,72) end,
        IsNextBot=function() return false end}
    actor={uid=1,lod=1,data={team={'residents'}},GetNPC=function() return npc end,GetPos=npc.GetPos,
        GetType=function() return 'citizen' end,GetState=function() return 'walk' end,IsAlive=function() return true end,
        InVehicle=function() return false end,Health=function() return 30 end}
    admin.bgn_ready=true
    local actors={}; for i=1,130 do actors[i]=actor end
    bgNPC.Actors.GetAll=function() return actors end
""")
load(roster, 'debug/sv_actor_overlay.lua')
roster.execute("""
    setcv('bgn_debug',0); timers.BGN_Debug_ActorOverlay(); assert(#sent==0)
    received['bgn.debug_roster'].f(admin); assert(#sent==0, 'debug disabled')
    now=102; setcv('bgn_debug',1); timers.BGN_Debug_ActorOverlay(); assert(#sent==0, 'no global stream')
    received['bgn.debug_roster'].f(admin)
    assert(#sent==1 and #sent[1][3]==128 and sent[1][4]==2, 'bounded roster reports omitted actors')
    assert(sent[1][3][1].team=='residents')
    received['bgn.debug_roster'].f(admin); assert(#sent==1, 'roster requests are throttled')
    now=104; admin.bgn_ready=false; received['bgn.debug_roster'].f(admin); assert(#sent==1)
    now=106; admin.bgn_ready=true; admin.IsAdmin=function() return false end
    received['bgn.debug_roster'].f(admin); assert(#sent==1, 'no non-admin positions')
""")

spawn = realm(True)
load(spawn, 'spawner/sh_spawn_view.lua')
spawn.execute('''
    setcv('bgn_spawn_radius',3000)
    setcv('bgn_spawn_radius_visibility',2500)
    setcv('bgn_spawn_block_radius',600)
    setcv('bgn_spawn_no_visibility_trace',0)
    bgNPC.Vision.PlayerCanSeePos=function(ply,pos) return ply.in_view or pos.x==2000 end
    function watcher(in_view)
        return {in_view=in_view, GetPos=function() return Vector() end,
            EyePos=function() return Vector(0,0,64) end,GetVehicle=function() end,InVehicle=function() return false end}
    end
    covered=true; exposed_height=nil; traces=0
    MASK_VISIBLE=1
    util.IsInWorld=function() return true end
    util.TraceLine=function(data)
        assert(data.filter~=nil, 'spawn traces must ignore the player whose eyes they start at')
        traces=traces+1
        return {Hit=covered and data.endpos.z~=exposed_height,StartSolid=trace_start_solid,
            HitPos=Vector(data.endpos.x-100,data.endpos.y,data.endpos.z)}
    end
''')
# Exercise the actual shared spawn/teleport predicate without the unrelated GLua continue loops.
spawn_source = (ROOT / 'spawner/sv_spawner.lua').read_text(encoding='utf-8-sig')
spawn.execute(spawn_source.split('local function FindSpawnLocationProcess', 1)[0]
              + '\nspawn_allowed = IsNotBlockSpawnPosition')
spawn.execute('''
    local behind,front=watcher(false),watcher(true)
    covered=false
    assert(spawn_allowed(Vector(1000,0,0),{behind}), 'open spots behind the player must allow population')
    assert(traces==0, 'offscreen spots need no cover traces')
    assert(not spawn_allowed(Vector(600,0,0),{behind}), 'block radius still applies behind the player')
    assert(not spawn_allowed(Vector(1000,0,0),{front}), 'exposed spots in view remain blocked')
    assert(not spawn_allowed(Vector(1000,0,0),{behind,front}), 'every player must allow the spot')
    assert(not spawn_allowed(Vector(2800,0,0),{front}), 'distant visible bodies remain blocked')
    covered=true; traces=0
    assert(spawn_allowed(Vector(1000,0,0),{front}) and traces==3,
        'covered front spots inside visibility radius may spawn outside block radius')
    assert(not spawn_allowed(Vector(600,0,0),{front}), 'cover cannot bypass block radius')
    traces=0
    assert(spawn_allowed(Vector(2800,0,0),{front}) and traces==3, 'distant covered bodies may spawn')
    for _,height in ipairs({10,40,64}) do
        exposed_height=height
        assert(not spawn_allowed(Vector(1000,0,0),{front}), 'any exposed body point blocks nearby spawning')
        assert(not spawn_allowed(Vector(2800,0,0),{front}), 'any exposed body point blocks distant spawning')
    end
    exposed_height=nil
    assert(spawn_allowed(Vector(1000,0,0),{behind}), 'initial offscreen search succeeds')
    behind.in_view=true; covered=false
    assert(not spawn_allowed(Vector(1000,0,0),{behind}), 'recheck rejects a player turning toward the spawn')
    behind.in_view=false
    local visible_actor={valid=true,GetPos=function() return Vector(2000,0,0) end}
    assert(not spawn_allowed(Vector(1000,0,0),{behind},visible_actor), 'visible actors must not teleport')
    setcv('bgn_spawn_block_radius',1200)
    assert(not spawn_allowed(Vector(1000,0,0),{behind}), 'final checks must read the current block radius')
    setcv('bgn_spawn_block_radius',600)
    assert(spawn_allowed(Vector(1000,0,0),{behind}), 'the current block radius is restored immediately')
    covered=true; trace_start_solid=true
    assert(not spawn_allowed(Vector(1000,0,0),{front}), 'starting inside geometry is not proof of cover')
''')

priority = realm(True)
load(priority, 'spawner/sh_spawn_view.lua')
priority.execute('''
    setcv('bgn_spawn_no_visibility_trace',0)
    prioritize=true; rolls=0; budgets=0; views=0; water_checks=0
    bgNPC.Util.Chance=function(percent) assert(percent==50); rolls=rolls+1; return prioritize end
    bgNPC.Tasks.Budget=function() budgets=budgets+1 end
    bgNPC.Vision.PlayerCanSeePos=function(ply,pos) views=views+1; return ply.all or ply.front==pos.y end
    bgNPC.Util.IsVectorInWater=function(pos) water_checks=water_checks+1; return wet or pos.y==1 end
    util.IsInWorld=function() return true end
    util.TraceLine=function(t) return {Hit=t.endpos.x~=2000,HitPos=Vector(t.endpos.x-100,t.endpos.y,t.endpos.z)} end
    setcv('bgn_spawn_radius_visibility',2500); setcv('bgn_spawn_block_radius',600)
''')
priority.execute(spawn_source.split('local function FindSpawnLocationProcess', 1)[0]
                 + '\nfind_front = FindFrontSpawnPosition')
priority.execute('''
    local function watcher(front)
        return {front=front,GetPos=function() return Vector() end,EyePos=function() return Vector(0,0,64) end,GetVehicle=function() end,InVehicle=function() return false end}
    end
    local points={}
    for i=1,1000 do
        local pos=Vector(1000,i,0); points[i]={GetPos=function() return pos end}
    end
    local original=points[1]
    local players={watcher(99),watcher(2)}
    assert(find_front(points,players)==points[2]:GetPos())
    assert(rolls==1 and budgets==0, 'stop at the first valid position without yielding')
    assert(points[1]==original and #points==1000, 'fallback list remains intact')
    prioritize=false
    local before=views
    local pos,checked=find_front(points,players)
    assert(pos==nil and checked==nil and views==before, 'ordinary searches do no priority work')
    prioritize=true; budgets=0; views=0
    pos,checked=find_front(points,{watcher(33)})
    assert(pos==nil and next(checked)==nil and budgets==0 and views==32,
        'priority examines at most 32 points regardless of graph size; other points remain fallbacks')
    local all=watcher(); all.all=true; wet=true; water_checks=0
    pos,checked=find_front(points,{all})
    assert(pos==nil and water_checks==32 and checked[32] and not checked[33],
        'failed priority candidates are marked to avoid repeating expensive validation')
    wet=false
    pos,checked=find_front({points[2]},{all},{valid=true,GetPos=function() return Vector(2000,0,0) end})
    assert(pos==nil and checked[1], 'priority cannot teleport a visible actor')
    assert(find_front({},players)==nil)
''')

teleport = realm(True)
teleport.execute('''
    bgNPC.Animator={Stop=function() end}
    allowed=true; stuck=false; callbacks=0
    bgNPC.IsHiddenSpawnPosition=function() return allowed end
    bgNPC.NPCIsStuck=function() return stuck end
    timer.Simple=function() error('teleport validation must not defer to another tick') end
    bgNPC.Util.EntityTimer=function(ent,name,delay,count,fn)
        assert(name=='teleport_visibility' and count==1)
        restore=function() fn(ent) end
    end
    npc={pos=Vector(),GetPos=function(self) return self.pos end,
        GetNoDraw=function(self) return self.hidden end,SetNoDraw=function(self,v) self.hidden=v end,
        GetNW2Bool=function(self) return self.knocked_down end,
        SetPos=function(self,pos) self.pos=pos end,PhysWake=function() end}
    actor={IsAlive=function() return true end,GetNPC=function() return npc end,
        CallStateAction=function() end,GetState=function() return 'walk' end,
        GetStateData=function() return {} end,ResetSequence=function() end}
''')
teleport.execute((ROOT / 'spawner/sv_actor_spawner.lua').read_text(encoding='utf-8-sig')
                 .split('local function InitActorsSpawner',1)[0])
teleport.execute('''
    local function done(success) callbacks=callbacks+1; result=success end
    bgNPC:RespawnActor(actor,Vector(1000,0,0),done)
    assert(callbacks==1 and result and npc.pos.x==1000, 'complete the entire teleport before returning')
    assert(npc.hidden and npc.bgn_teleport_hidden, 'break interpolation between hidden endpoints')
    restore()
    assert(not npc.hidden and not npc.bgn_teleport_hidden, 'restore the teleported body')
    allowed=false
    bgNPC:RespawnActor(actor,Vector(2000,0,0),done)
    assert(callbacks==2 and not result and npc.pos.x==1000, 'reject a now-visible destination without moving')
    allowed=true; stuck=true
    bgNPC:RespawnActor(actor,Vector(2000,0,0),done)
    assert(callbacks==3 and not result and npc.pos.x==1000, 'roll back a blocked teleport within the same call')
    assert(not npc.hidden, 'failed teleports must not interrupt visibility')
    stuck=false
    bgNPC:RespawnActor(actor,Vector(2000,0,0),done)
    npc.knocked_down=true
    restore()
    assert(npc.hidden and not npc.bgn_teleport_hidden, 'knockdown owns visibility until recovery')
''')

recycle = realm(True)
load(recycle, 'spawner/sh_spawn_view.lua')
recycle.execute('''
    setcv('bgn_actor_unseen_time',30); setcv('bgn_enable',1); setcv('bgn_actors_teleporter',0)
    bgNPC.Tasks.Remove=function() end
    bgNPC.Config={IsTypeActive=function() return true end,GetPopulationLimit=function() return 10 end}
    bgNPC.Actors.GetNPCsByType=function() return {npc} end
    bgNPC.Actors.Count=function() return 1 end
    bgNPC.IsPatrollingArea=function() return patrolling end
    bgNPC.InSpawnView=function(ply) return ply.looking end
    setcv('bgn_spawn_radius',3000)
    npc={valid=true,GetPos=function() return Vector(4000,0,0) end}
    viewers={{valid=true,looking=false},{valid=true,looking=false}}
    for _,ply in ipairs(viewers) do
        ply.GetPos=function(self) return self.pos or Vector() end
        ply.GetVelocity=function() return Vector() end
        ply.GetVehicle=function(self) return self.car end
        ply.InVehicle=function(self) return self.car~=nil end
    end
    player.GetHumans=function() return viewers end
    actor={mechanics={},data={},GetNPC=function() return npc end,IsAlive=function() return true end,
        InVehicle=function() return in_vehicle end,
        GetData=function(self) return self.data end,
        GetType=function() return 'citizen' end,HasState=function() return busy end,
        Remove=function() removed=removed+1 end}
    bgNPC.Actors.GetAll=function() return {actor} end
    removed=0
''')
recycle_source = luajit_source('spawner/sv_actor_remover.lua')
recycle_source = recycle_source.split("bgNPC.Tasks.Add('bgn_actors_remover_process'",1)[0]
recycle.execute(spawn_source.split('local function IsNotBlockSpawnPosition', 1)[0])
recycle.execute('bgNPC.IsPointHiddenFrom=function(ply) return ply.blocked end')
recycle.execute(recycle_source + '\ncan_recycle=CanRecycle; run_recycle=run_remover_process_async')
recycle.execute('''
    hooks.BGN_InitActor.BGN_Recycle_LastSeen(actor)
    assert(not can_recycle(actor,viewers))
    viewers[1].car={valid=true,GetParent=function() end,GetVelocity=function()
        return {LengthSqr=function() return 800^2 end,GetNormalized=function() return Vector(1,0,0) end}
    end}
    now=101; assert(not can_recycle(actor,viewers), 'keep a short grace period for drivers')
    now=102; assert(can_recycle(actor,viewers), 'distant unseen actors can follow a driver')
    viewers[2].pos=Vector(1000,0,0)
    assert(not can_recycle(actor,viewers), 'another player within range keeps the normal delay')
    viewers[1].car=nil; viewers[2].pos=nil
    now=129; assert(not can_recycle(actor,viewers))
    now=130; assert(can_recycle(actor,viewers), 'recycle after N unseen seconds regardless of distance')
    viewers[2].looking=true
    assert(not can_recycle(actor,viewers) and actor.__last_player_interaction==130,
        'any player seeing the actor resets the timer at final validation')
    viewers[2].blocked=true
    now=159; assert(not can_recycle(actor,viewers))
    now=160; assert(can_recycle(actor,viewers), 'looking through a wall does not count as seeing')
    local function pass() run_recycle(function() end,function() end,{actor},1) end
    actor.scenic_debug_item={}
    pass(); assert(removed==0, 'owned scenic tests are never removed or recycled')
    setcv('bgn_enable',0); pass(); assert(removed==0, 'test exclusion also applies when the population is disabled')
    local humans=player.GetHumans; player.GetHumans=function() return {} end
    pass(); assert(removed==0, 'no-player cleanup cannot remove an owned test')
    player.GetHumans=humans; setcv('bgn_enable',1)
    actor.scenic_debug_item=nil
    actor.eternal=true; pass(); assert(removed==0)
    actor.eternal=false; in_vehicle=true; pass(); assert(removed==0, 'vehicle occupants have independent lifecycle')
    timers.BGN_Actors_LastSeen(); assert(actor.__last_player_interaction==now)
    in_vehicle=false; actor.__last_player_interaction=130
    actor.eternal=false; actor.state_lock=true; pass(); assert(removed==0)
    actor.state_lock=false; busy=true; pass(); assert(removed==0)
    busy=false
    hooks.BGN_PreRemoveNPC={test=function() return true end}; pass(); assert(removed==0)
    hooks.BGN_PreRemoveNPC={}
    viewers[2].blocked=false; pass(); assert(removed==0, 'fresh visibility prevents removal after timeout')
    viewers[2].looking=false; now=190
    bgNPC.Config.GetWantedLevel=function() end
    patrolling=true; pass(); assert(removed==0, 'keep unseen patrol in its area')
    patrolling=false; pass(); assert(removed==1, 'unseen eligible actors are removed')
    setcv('bgn_actors_teleporter',1)
    bgNPC.EnterActorInExistVehicle=function() return false end
    bgNPC.SpawnVehicleWithActor=function() return false end
    bgNPC.FindZoneSpawnPosition=function() end
    bgNPC.FindSpawnPositionAsync=function() return Vector(1000,0,0) end
    bgNPC.IsValidSpawnArea=function() return true end
    bgNPC.IsHiddenSpawnPosition=function() return true end
    actor.RandomState=function() end
    moved=0
    bgNPC.RespawnActor=function(_,_,_,callback) moved=moved+1; callback(true) end
    pass()
    assert(moved==1 and actor.__last_player_interaction==190, 'successful teleport restarts the unseen timer')
    pass(); assert(moved==1, 'freshly teleported actors must not immediately teleport again')
    now=220
    run_recycle(function() viewers[1].looking=true end,function() end,{actor},1)
    assert(moved==1, 'a player who sees the actor after the boundary yield must prevent teleport')
    setcv('bgn_actor_unseen_time',0)
    viewers[1].looking=true; assert(not can_recycle(actor,viewers), 'zero timeout never permits visible removal')
''')

client = realm(False)
load(client, 'core/sh_cvars.lua')
client.execute('''
    bgNPC.CVars.Register('bgn_wanted_time',30)
    local calls=0; local previous,latest
    bgNPC.CVars.OnChange('bgn_wanted_time',function(_,old,new)
        calls=calls+1; previous,latest=old,new
    end,'regression')
    setcv('bgn_wanted_time',180)
    assert(calls==0 and sent[1][1]=='bgn.cvar_set')
    received['bgn.cvar'].f(nil,'bgn_wanted_time','180')
    assert(calls==1,'admin confirmation must notify even when the local cvar already matches')
    assert(previous=='30' and latest=='180')
    received['bgn.cvar'].f(nil,'bgn_wanted_time','180')
    assert(calls==1,'duplicate confirmation must not notify twice')
    admin.IsAdmin=function() return false end
    setcv('bgn_wanted_time',10)
    assert(GetConVar('bgn_wanted_time'):GetString()=='180' and calls==1,'unauthorized edit reverts')
    received['bgn.cvar'].f(nil,'bgn_wanted_time','45')
    assert(calls==2 and GetConVar('bgn_wanted_time'):GetString()=='45','remote server changes notify non-admins too')
''')
load(client, 'systems/wanted/sh_wanted_class.lua', 'systems/wanted/cl_wanted_sync.lua')
client.execute('''
    local target={valid=true}; local wanted=bgNPC.Modules.Get('wanted')
    received.bgn_module_wanted_AddWanted.f(nil,target,300)
    local w=wanted:GetWanted(target)
    assert(w.wait_time==300,'server duration wins over a stale client cvar')
    received.bgn_module_wanted_UpdateWaitTime.f(nil,target,290)
    assert(w.wait_time==290,'client must not clamp the server countdown')
    received.bgn_module_wanted_UpdateWanted.f(nil,target,600)
    assert(w.wait_time==600)
''')

server = realm(True)
load(server, 'core/sh_cvars.lua')
server.execute('''
    for _,name in ipairs({'bgn_enable_wanted_mode','bgn_wanted_police_instantly','bgn_arrest_mode'}) do
        bgNPC.CVars.Register(name,1)
    end
    bgNPC.CVars.Register('bgn_wanted_time',30)
    setcv('bgn_wanted_impunity_limit',5); setcv('bgn_wanted_detection_radius',2500)
''')
load(server, 'core/sh_util.lua', 'core/sh_tasks.lua', 'systems/wanted/sh_wanted_class.lua', 'systems/wanted/sv_wanted_actions.lua')
server.execute('''
    local wanted=bgNPC.Modules.Get('wanted')
    local function target() return {valid=true, IsPlayer=function() return true end, Alive=function() return true end, Health=function() return 100 end} end
    local a,b,c=target(),target(),target()
    local w=wanted:AddWanted(a); wanted:AddWanted(b); wanted:AddWanted(c)
    setcv('bgn_wanted_time',180)
    assert(w.wait_time==180 and w.time_reset==now+180,'active wanted timer updates immediately')
    local first=#sent+1
    hook.Run('BGN_PlayerReady',admin)
    local synced=0
    for i=first,#sent do if sent[i][1]=='bgn_module_wanted_UpdateLevel' then synced=synced+1 end end
    assert(synced==3,'late joiner receives every wanted target')
    setcv('bgn_enable_wanted_mode',0)
    assert(#wanted:GetAllWanted()==0,'disabling wanted clears every target, not every other target')
    setcv('bgn_enable_wanted_mode',1)
    local actor={HasTeam=function(_,team) return team=='police' end}
    bgNPC.Actors.GetAll=function() return {{GetNPC=function() return {} end,HasTeam=actor.HasTeam}} end
    bgNPC.Combat.CanWitness=function() return true end
    setcv('bgn_wanted_impunity_limit',0); setcv('bgn_wanted_police_instantly',0)
    hook.Run('BGN_OnKilledActor',actor,a); assert(not wanted:HasWanted(a))
    setcv('bgn_wanted_police_instantly',1)
    hook.Run('BGN_OnKilledActor',actor,a); assert(wanted:HasWanted(a),'police switch works with kill threshold disabled')
    wanted:RemoveWanted(a); setcv('bgn_wanted_police_instantly',0); setcv('bgn_wanted_impunity_limit',2)
    actor.HasTeam=function() return false end
    hook.Run('BGN_OnKilledActor',actor,a); assert(not wanted:HasWanted(a))
    hook.Run('BGN_OnKilledActor',actor,a); assert(wanted:HasWanted(a),'threshold fires on the specified kill')
    local detections=0
    local npc={valid=true,GetPos=function() return Vector(1000,0,0) end}
    a.GetPos=function() return Vector(0,0,0) end
    local resident={IsAlive=function() return true end, GetNPC=function() return npc end,
        HasTeam=function() return false end,GetReactionForProtect=function() return 'fear' end,SetState=function() end,
        HasState=function() return false end, EqualStateGroup=function() return true end,
        AddEnemy=function() detections=detections+1 end}
    bgNPC.Actors.GetByTeam=function() return {resident} end
    function a:EntIndex() return 1 end
    function resident:HasTeam(team) return team=='residents' end
    function resident:HasEnemy() return detections>0 end
    function resident:RememberSight() end
    function bgNPC.Actors.Get(ent) if ent==npc then return resident end end
    function bgNPC.Vision.SeesPlayer(_,ply) return ply==a end
    getmetatable(Vector()).__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
    ents={FindInBox=function(low,high)
        assert(low.x==-2500 and high.x==2500)
        return {npc}
    end}
    SysTime=CurTime
    ErrorNoHalt=error
    timers.BGN_Timer_CheckingTheWantesStatusOfTargets()
    assert(detections==0 and bgNPC.Tasks.Exists('BGN_WantedSight_1'))
    hook.Run('Think')
    assert(detections==1,'visible resident at 1000 units detects the target within a 2500-unit radius')
    w=wanted:GetWanted(a); w:LevelDown()
    assert(not wanted:HasWanted(a),'last wanted level can be removed')
''')

load(server, 'nav/io/sv_map_save.lua')
server.execute("function bgNPC.SpawnAreaPath(map) return 'background_npcs/spawn_area/'..map..'.dat' end")
load(server, 'core/sh_class.lua', 'nav/sh_astar.lua', 'nav/sh_node_graph.lua', 'nav/sv_nav.lua',
     'nav/providers/sv_graph_provider.lua', 'nav/providers/sv_custom_provider.lua',
     'nav/io/sh_nav_editor.lua', 'nav/legacy/sh_legacy_nodes.lua', 'nav/io/sh_route_dupe.lua')
server.execute('''
    for name,test in pairs(tests) do test(function(ok,msg) assert(ok,name..': '..msg) end) end
    files['citizens_points/gm_test.json']=util.TableToJSON({
        {pos=Vector(0,0,0),parents={2}},{pos=Vector(200,0,0),parents={1}}})
    assert(bgNPC.LegacyNodes.Exists(),'old directory detected')
    files['background_npcs/nodes/gm_test.dat']=util.Compress(util.TableToJSON({version='1.2',nodes={
        {position=Vector(10,0,0),parents={2},links={walk={2}}},
        {position=Vector(210,0,0),parents={1},links={walk={1}}}}}))
    local newest=bgNPC.LegacyNodes.Convert()
    assert(newest:GetPos(1).x==10 and newest:IsLinked(1,2,'walk'),'compressed 1.2 route takes precedence')
    assert(bgNPC.Nav.Load() and bgNPC.Nav.Count()==2,'old directory participates in automatic provider selection')
    local saved=files['background_npcs/graph/gm_test.dat']
    local converted=bgNPC.NodeGraph.Deserialize(saved)
    assert(converted and converted:Count()==2 and converted:IsLinked(1,2,'walk'),'automatic conversion writes the current graph format')
    assert(bgNPC.Nav.GetProvider().source=='file','converted route is a saved graph')
    local legacy=files['background_npcs/nodes/gm_test.dat']
    files['background_npcs/nodes/gm_test.dat']='broken old file'
    assert(bgNPC.Nav.Load() and files['background_npcs/graph/gm_test.dat']==saved,'a valid new graph takes precedence over legacy files')
    files['background_npcs/nodes/gm_test.dat']=legacy
    commands.bgn_save_map(admin)
    local dupe=sent[#sent][3]
    assert(dupe.id=='BGN_NODES' and dupe.map=='gm_test','save produces a route duplication')
    received.bgn_route_dupe_load.f(admin,dupe)
    assert(bgNPC.Nav.GetProvider().source=='dupe' and bgNPC.Nav.Count()==2,'dupe activates navigation')
    assert(files['background_npcs/graph/gm_test.dat']==saved,'loading a dupe does not overwrite saved routes')
    assert(received.bgn_route_dupe_load.opts.admin,'server loading is admin only')
    local active=bgNPC.Nav.GetProvider()
    hooks.CanArmDupe={blocked=function() return false end}
    received.bgn_route_dupe_load.f(admin,dupe)
    assert(bgNPC.Nav.GetProvider()==active,'server enforces duplicator restrictions too')
    local bad={format='bgn_graph',version=2,nodes={0,0,0},links={1,2,1}}
    assert(bgNPC.NodeGraph.FromTable(bad)==nil,'dangling graph link rejected')
    bad.links={}; bad.nodes={0,0,0/0}
    assert(bgNPC.NodeGraph.FromTable(bad)==nil,'non-finite graph position rejected')
    files['background_npcs/graph/gm_test.dat']='broken graph'
    local provider=bgNPC.Nav.CustomProvider()
    assert(provider:Load(),'broken new graph can be recovered from the old directory')
    assert(bgNPC.NodeGraph.Deserialize(files['background_npcs/graph/gm_test.dat']):Count()==2,'recovered graph is saved')
    files['background_npcs/graph/gm_test.dat']=nil
    local write=file.Write
    file.Write=function() end
    local ok,err=provider:Load()
    local active=bgNPC.Nav.GetProvider()
    assert(not bgNPC.Nav.Load(),'navigation reports conversion persistence failure')
    assert(bgNPC.Nav.GetProvider()==active,'failed conversion keeps the previous active provider')
    file.Write=write
    assert(not ok and err:find('could not save graph',1,true),'conversion reports a failed disk write')
''')
server.execute('''
    files={
        ['background_npcs/nodes/gm_alpha.dat']='old',
        ['citizens_points/gm_alpha.json']='old duplicate',
        ['citizens_points/rp_zeta.json']='old',
        ['background_npcs/nodes/gm_bravo.dat']='old',
        ['background_npcs/graph/gm_bravo.dat']='',
        ['background_npcs/nodes/gm_empty.dat']='',
        ['citizens_points/gm_notes.txt']='ignore',
        ['citizens_points/gm_test.json']=util.TableToJSON({version='1.2',nodes={
            {position=Vector(0,0,0),parents={},links={}}}}),
    }
    local maps=bgNPC.LegacyNodes.GetConvertibleMaps()
    assert(table.concat(maps,',')=='gm_alpha,gm_test,rp_zeta','unique sorted maps, no new graphs or empty/other files')
    local command=bgNPC.Commands.list.bgn_convert_legacy_nodes
    local suggestions=command.autocomplete('bgn_convert_legacy_nodes',' gm_')
    assert(#suggestions==2 and suggestions[1]=='bgn_convert_legacy_nodes "gm_alpha"','prefix autocomplete')
    received.bgn_legacy_maps_request.f(admin)
    assert(sent[#sent][1]=='bgn_legacy_maps' and #sent[#sent][3]==3,'server supplies remote map list')
    assert(received.bgn_legacy_maps_request.opts.admin,'map list requests require admin rights')
    command.server(admin,'bgn_convert_legacy_nodes',{})
    assert(files['background_npcs/graph/gm_test.dat'],'no argument converts the current map')
    assert(table.concat(bgNPC.LegacyNodes.GetConvertibleMaps(),',')=='gm_alpha,rp_zeta','converted map disappears')
    assert(#sent[#sent][3]==2,'caller receives updated suggestions after conversion')
''')

load(client, 'core/sh_class.lua', 'nav/sh_node_graph.lua')
client.execute('''
    bgNPC.NavEditor={}
    engine={OpenDupe=function(name) return {data=files[name]} end, WriteDupe=function() return true end}
    render={Capture=function() return 'jpeg' end}
    local ordinary=0
    concommand.Add('dupe_arm',function() ordinary=ordinary+1 end)
    ordinary_dupes=function() return ordinary end
''')
load(client, 'nav/io/sh_route_dupe.lua')
client.execute('''
    hook.Run('InitPostEntity')
    files.regular=util.TableToJSON({Entities={},Constraints={}})
    commands.dupe_arm(admin,'dupe_arm',{'regular'})
    assert(ordinary_dupes()==1,'normal Sandbox duplications still reach the original command')
    files.route=util.TableToJSON({id='BGN_NODES',slibrary=true,data={}})
    admin.IsAdmin=function() return true end
    commands.dupe_arm(admin,'dupe_arm',{'route'})
    assert(sent[#sent][1]=='bgn_route_dupe_load' and ordinary_dupes()==1,'route dupes use the addon channel')
    hooks.CanArmDupe={blocked=function() return false end}
    local count=#sent
    commands.dupe_arm(admin,'dupe_arm',{'route'})
    assert(#sent==count,'server restrictions on arming dupes are respected')
''')
load(client, 'nav/legacy/sh_legacy_nodes.lua')
client.execute('''
    received.bgn_legacy_maps.f(nil,{'gm_remote','rp_remote'})
    local command=bgNPC.Commands.list.bgn_convert_legacy_nodes
    local suggestions=command.autocomplete('bgn_convert_legacy_nodes',' GM_')
    assert(#suggestions==1 and suggestions[1]=='bgn_convert_legacy_nodes "gm_remote"','client uses server maps, case insensitive')
    assert(sent[#sent][1]=='bgn_legacy_maps_request','autocomplete refreshes the list')
    local count=#sent
    command.autocomplete('bgn_convert_legacy_nodes','')
    assert(#sent==count,'typing does not request a new list on every key press')
    received.bgn_legacy_maps.f(nil,{})
    assert(#command.autocomplete('bgn_convert_legacy_nodes','')==0,'updated list removes converted maps')
''')

# Exercise GMod's entity-copy callback with a body/brain reference cycle and rebuild actor identity on paste.
server.execute('''
    modifiers={}
    duplicator={RegisterEntityModifier=function(name,f) modifiers[name]=f end}
    bgNPC.Config={GetActor=function(name) if name=='citizen' then return {} end end}
    bgNPC.Actors.Get=function(npc) return npc.BGN_ACTOR_OBJECT end
    local npc={valid=true}
    local actor={npc=npc,info={name='Saved citizen',gender='female'}}
    actor.body={actor=actor}; actor.brain={actor=actor}
    function actor:GetNPC() return self.npc end
    function actor:GetType() return 'citizen' end
    function actor:GetName() return self.info.name end
    function actor:GetGender() return self.info.gender end
    function actor:InVehicle() return false end
    npc.BGN_ACTOR_OBJECT=actor
    npc.EntityMods={other_addon={keep=true}}
    npc.OnEntityCopyTableFinish=function(_,data) data.original_callback=true end
    bgNPC.Actors.GetAll=function() return {actor} end
    saved_npc=npc
    bgNPC.Actor={Create=function(ent,actor_type)
        local a={type=actor_type,info={}}
        function a:SetName(name) self.info.name=name end
        function a:SetGender(gender) self.info.gender=gender end
        ent.BGN_ACTOR_OBJECT=a; return a
    end}
''')
load(server, 'actor/events/sv_save_restore.lua')
server.execute('''
    local data={BGN_ACTOR_OBJECT=saved_npc.BGN_ACTOR_OBJECT,isBgnActor=true,EntityMods=saved_npc.EntityMods}
    assert(not pcall(util.TableToJSON,data),'reproduce the actor body/brain cycle before filtering')
    saved_npc:OnEntityCopyTableFinish(data)
    assert(data.original_callback and data.EntityMods.other_addon.keep,'existing addon copy callback and modifiers preserved')
    assert(not data.isBgnActor and not data.BGN_ACTOR_OBJECT,'runtime actor graph excluded from the save')
    assert(saved_npc.BGN_ACTOR_OBJECT.body.actor==saved_npc.BGN_ACTOR_OBJECT,'saving does not modify the live actor')
    assert(saved_npc.EntityMods.bgn_actor==nil,'copy metadata does not mutate the live entity modifiers')
    local json=util.TableToJSON(data)
    local restored={valid=true}
    modifiers.bgn_actor(nil,restored,util.JSONToTable(json).EntityMods.bgn_actor)
    local actor=restored.BGN_ACTOR_OBJECT
    assert(actor.type=='citizen' and actor.info.name=='Saved citizen' and actor.info.gender=='female','actor identity rebuilt on paste/load')
    modifiers.bgn_actor(nil,{valid=true},{type='missing'})
    local callback=saved_npc.OnEntityCopyTableFinish
    hook.Run('BGN_InitActor',saved_npc.BGN_ACTOR_OBJECT)
    assert(saved_npc.OnEntityCopyTableFinish==callback,'copy hook is not wrapped twice')
''')

# Run the shared command's real client forwarding, server export, client download and generated route pack.
load(server, 'nav/io/sh_compile.lua')
server.execute('''
    files={}
    local graph=bgNPC.NodeGraph(); graph:AddNode(Vector(123,456,0))
    bgNPC.Nav.Load('custom',graph)
    files['background_npcs/graph/gm_test.dat']='stale file'
    files['background_npcs/seats/gm_test.dat']='seats'
    commands.bgn_compile(admin)
    local result=sent[#sent]
    assert(result[1]=='bgn_compile_result' and result[2]==admin and result[5]==2,'server sends route pack to the caller')
    compiled_map,compiled_code,compiled_count=result[3],result[4],result[5]
    assert(files['background_npcs/compile/bgn_compile_gm_test.txt']==compiled_code,'server export retained')
    files={}; assert(loadstring(compiled_code))()
    local copy=bgNPC.NodeGraph.Deserialize(files['background_npcs/graph/gm_test.dat'])
    assert(copy and copy:GetPos(1).x==123,'export uses the active in-memory graph instead of a stale file')
    assert(files['background_npcs/seats/gm_test.dat']=='seats','route pack restores seats too')
''')
client.execute('''
    dialogs={}
    function Derma_Message(text) dialogs[#dialogs+1]=text end
''')
load(client, 'core/sh_commands.lua', 'nav/io/sh_compile.lua')
client.execute('''
    commands.bgn_compile(admin,'bgn_compile',{})
    assert(sent[#sent][1]=='bgn.command' and sent[#sent][2]=='bgn_compile','spawn menu command forwards to server')
''')
client.globals().received['bgn_compile_result']['f'](
    None, server.globals().compiled_map, server.globals().compiled_code, server.globals().compiled_count)
client.execute('''
    assert(files['background_npcs/compile/bgn_compile_gm_test.txt'],'client gets a local copy of the export')
    assert(#dialogs==1 and dialogs[1]:find('garrysmod/data/',1,true),'visible result shows the local output path')
''')
server.execute('''
    notices={}
    bgNPC.Util.Notify=function(_,text,kind) notices[#notices+1]={text,kind} end
    local write=file.Write
    file.Write=function() end
    local count=#sent
    commands.bgn_compile(admin)
    file.Write=write
    assert(#sent==count and #notices==1 and notices[1][2]==NOTIFY_ERROR,'server write failure is visible, no false success')
    files={}; bgNPC.Nav.Load('custom',bgNPC.NodeGraph())
    commands.bgn_compile(admin)
    assert(#notices==2 and notices[2][2]==NOTIFY_ERROR,'nothing to export produces visible feedback')
''')
client.execute('''
    local write=file.Write
    files['background_npcs/compile/bgn_compile_gm_test.txt']=nil
    file.Write=function() end
    local failures=0
    bgNPC.Util.Notify=function(_,_,kind) if kind==NOTIFY_ERROR then failures=failures+1 end end
    received.bgn_compile_result.f(nil,'gm_test','export',1)
    file.Write=write
    assert(failures==1 and #dialogs==1,'client write failure does not show success')
''')

server.execute('''
    local nodes={}
    for i=1,6002 do
        nodes[i]={position=Vector(i+0.125,0,-0.03125),parents={},links={walk={}}}
        if i>1 then nodes[i].parents[1]=i-1; nodes[i].links.walk[1]=i-1 end
    end
    local json=util.TableToJSON({version='1.2',nodes=nodes})
    assert(util.JSONToTable(json)==nil,'fixture exceeds the default JSON reader key limit')
    local graph=bgNPC.LegacyNodes.ToGraph(json)
    assert(graph and graph:Count()==6002 and graph:LinksCount()==6001,'large legacy conversion ignores engine JSON limits')
    bgNPC.Nav.Load('custom',graph)
    commands.bgn_save_map(admin)
    local dupe=sent[#sent][3]
    assert(dupe.encoding=='bgn_map_base64' and isstring(dupe.data.graph),'map duplication carries an encoded graph')
    local old={id='BGN_NODES',encoding='bgn_graph_base64',data=dupe.data.graph}
    assert(bgNPC.NavEditor.GraphFromDupe(old):Count()==6002,'graph-only duplications remain readable')
    local copy=bgNPC.NavEditor.GraphFromDupe(util.JSONToTable(util.TableToJSON(dupe),true))
    assert(copy and copy:Count()==6002 and copy:LinksCount()==6001,'large route duplication round trip')
    for i=1,6002 do assert(copy:GetPos(i)==graph:GetPos(i),'duplication coordinates preserved') end
    for i=2,6002 do assert(copy:IsLinked(i-1,i,'walk'),'duplication walk links preserved') end
    received.bgn_nav_editor_save.f(admin,graph:Serialize())
    assert(sent[#sent][1]=='bgn_nav_editor_saved' and sent[#sent][3]==true,'save acknowledged after persistence')
    received.bgn_nav_editor_request.f(admin)
    local reloaded=bgNPC.NodeGraph.Deserialize(sent[#sent][3])
    assert(reloaded and reloaded:Count()==6002 and reloaded:LinksCount()==6001,'large editor save/load preserves counts')
    for i=1,6002 do assert(reloaded:GetPos(i)==graph:GetPos(i),'editor coordinates preserved') end
    for i=2,6002 do assert(reloaded:IsLinked(i-1,i,'walk'),'editor walk links preserved') end
''')

server.execute('''
    files={}; notices={}
    bgNPC.Util.Notify=function(_,text,kind) notices[#notices+1]={text,kind} end
    local vec=getmetatable(Vector())
    function vec.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
    function vec.__mul(a,b) return Vector(a.x*b,a.y*b,a.z*b) end
    function vec:GetNormalized() local n=self:Distance(Vector()); return Vector(self.x/n,self.y/n,self.z/n) end
    function vec:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
    bgNPC.Tasks.Add=function(id,f) tasks[id]=f end
    bgNPC.Tasks.Remove=function(id) tasks[id]=nil end
    bgNPC.Tasks.Exists=function(id) return tasks[id]~=nil end
    tasks={}
    util.TraceHull=function() return {Hit=false,StartSolid=false} end
''')
load(server, 'nav/generator/sv_generator.lua')
server.execute('''
    local graph=bgNPC.NodeGraph()
    for i=1,4 do graph:AddNode(Vector((i-1)*100,0,0)) end
    graph:RemoveNode(2); graph:Link(1,3,'walk'); graph:Link(3,4,'walk')
    assert(bgNPC.Nav.Load('custom',graph))
    bgNPC.NavGenerator.Start({seeds={}})
    tasks.BGN_NavGenerator(function() end,function() end,function() end)
    assert(graph:Count()==3 and graph:IsLinked(1,3,'walk') and graph:IsLinked(3,4,'walk'),
        'generator simplification must preserve existing corridor points')
    assert(bgNPC.NavGenerator.IsRunning())
    bgNPC.NavGenerator.Stop()
    setcv('bgn_runtime_generator_grid_offset',200); setcv('bgn_nav_generator_max_nodes',6)
    util.PointContents=function() return 0 end; CONTENTS_WATER=1
    util.TraceHull=function(tr)
        if tr.start.x==tr.endpos.x and tr.start.y==tr.endpos.y and tr.start.y==0
            and (tr.start.x==1000 or tr.start.x==1200 or tr.start.x==1400) then
            return {Hit=true,StartSolid=false,HitNormal=Vector(0,0,1),HitPos=Vector(tr.start.x,0,0)}
        end
        return {Hit=false,StartSolid=false}
    end
    local generated=bgNPC.NodeGraph.FromTable(graph:ToTable())
    assert(bgNPC.Nav.Load('custom',generated))
    bgNPC.NavGenerator.Start({seeds={Vector(1000,0,0)}})
    tasks.BGN_NavGenerator(function() end,function() end,function() end)
    assert(generated:Count()==5 and generated:GetPos(2).x==200,'new corridors are simplified while old nodes survive')
    assert(not generated:FindNearest(Vector(1200,0,0),1) and generated:IsLinked(4,6,'walk'),
        'new middle point is merged into a walkable corridor')
    assert(bgNPC.Nav.Load('custom',graph) and not bgNPC.NavGenerator.IsRunning())
    bgNPC.NavGenerator.Start({seeds={}})
    received.bgn_nav_editor_save.f(admin,graph:Serialize())
    assert(not bgNPC.NavGenerator.IsRunning(),'loading a saved graph stops tasks that could overwrite it')
    assert(graph.max_id==4 and graph:Exists(4) and not graph:Exists(2),'save does not invalidate live editor or generator ids')
    local path=bgNPC.Nav.CustomProvider.GraphPath()
    local saved=files[path]
    bgNPC.Nav.GetProvider():GetGraph():AddNode(Vector(999,0,0))
    received.bgn_nav_editor_request.f(admin)
    local loaded=bgNPC.NodeGraph.Deserialize(sent[#sent][3])
    assert(loaded:Count()==3 and loaded:GetPos(3).x==300,'Load points reads disk instead of a mutated active graph')
    assert(bgNPC.Nav.Load('custom',graph))
    received.bgn_nav_editor_request.f(admin)
    assert(bgNPC.NodeGraph.Deserialize(sent[#sent][3]):Count()==3,'unsaved route duplications remain editable')
    local other=bgNPC.Class('OtherProvider',bgNPC.Nav.Provider)
    other.IsAvailable=function() return true end
    bgNPC.Nav.RegisterProvider('other',other); setcv('bgn_nav_provider','other')
    assert(bgNPC.Nav.Load() and bgNPC.Nav.GetName()=='other')
    received.bgn_nav_editor_request.f(admin)
    loaded=bgNPC.NodeGraph.Deserialize(sent[#sent][3])
    assert(loaded:Count()==3,'saved editor points load with another forced navigation provider')
    local active=bgNPC.Nav.GetProvider()
    received.bgn_nav_editor_save.f(admin,'broken')
    assert(files[path]==saved and bgNPC.Nav.GetProvider()==active and notices[#notices][2]==NOTIFY_ERROR,
        'invalid saves keep both the saved route and active provider')
    assert(sent[#sent][1]=='bgn_nav_editor_saved' and sent[#sent][3]==false,'failed saves are acknowledged')
    graph:AddNode(Vector(400,0,0))
    local write=file.Write; file.Write=function() end
    received.bgn_nav_editor_save.f(admin,graph:Serialize())
    assert(files[path]==saved and bgNPC.Nav.GetProvider()==active and notices[#notices][2]==NOTIFY_ERROR,
        'disk write failure never reports success or replaces navigation')
    local chat
    admin.ChatPrint=function(_,text) chat=text end
    files['background_npcs/nodes/gm_test.json']=util.TableToJSON({version='1.2',nodes={
        {position=Vector(1000,0,0),parents={},links={}}}})
    local sent_count=#sent
    commands.bgn_convert_legacy_nodes(admin,'bgn_convert_legacy_nodes',{})
    assert(chat:find('Conversion failed',1,true) and #sent==sent_count and files[path]==saved,
        'explicit conversion reports a failed write and keeps the previous route')
    file.Write=write
    files['background_npcs/nodes/gm_test.json']=nil; files[path]='broken'
    sent_count=#sent
    received.bgn_nav_editor_request.f(admin)
    assert(#sent==sent_count and notices[#notices][2]==NOTIFY_ERROR,'bad saved route produces an error instead of an empty graph')
''')

load(client, 'nav/io/sh_nav_editor.lua')
client.execute('''
    local editor=bgNPC.NavEditor
    local graph=bgNPC.NodeGraph(); graph:AddNode(Vector(1,2,3)); editor.graph=graph
    local loaded=0
    hook.Add('BGN_NavEditorGraphLoaded','regression',function() loaded=loaded+1 end)
    received.bgn_nav_editor_graph.f(nil,'broken')
    assert(editor.graph==graph and loaded==0,'bad downloads preserve client edits and do not fire loaded hooks')
    local count=#sent
    editor.SaveGraph(); editor.RequestGraph(); editor.SaveGraph()
    assert(#sent==count+1 and sent[#sent][1]=='bgn_nav_editor_save','immediate load waits for save completion, duplicate saves are ignored')
    received.bgn_nav_editor_saved.f(nil,true)
    assert(#sent==count+2 and sent[#sent][1]=='bgn_nav_editor_request' and not editor.saving,
        'queued load starts only after successful persistence acknowledgement')
    received.bgn_nav_editor_graph.f(nil,graph:Serialize())
    assert(editor.graph:Count()==1 and loaded==1,'valid download replaces the graph and fires the loaded hook')
    editor.SaveGraph(); editor.RequestGraph(); count=#sent
    received.bgn_nav_editor_saved.f(nil,false)
    assert(#sent==count and not editor.saving and not editor.load_after_save,'failed save keeps edits instead of loading the old route')
''')

# Arrest callbacks must retain the final pose until the fading entity is removed.
arrest = realm(True)
arrest.execute('''
    bgNPC.Actor={InVehicle=function() return false end}; bgNPC.Assert={Arg=function() end}
    list.Set('BGN_Modules','wanted',{RemoveWanted=function() end,HasWanted=function() return false end})
    bgNPC.Animator={Stop=function() error('arrest released the NPC during fade') end}
    bgNPC.States={Register=function(name,_,state) bgNPC.States[name]=state end}
''')
load(arrest, 'actor/components/sh_animation.lua', 'brain/fsm/states/sv_arrest.lua')
arrest.execute('''
    for _,sequence in ipairs({'arrestcurious','checkmale'}) do
        local component={detention=true,arrest_time=0,holders={}}
        local module=bgNPC.Modules.Get('player_arrest')
        module.CheckCompliance=function() end
        module.HasTarget=function() return true end
        module.GetTarget=function() return component end
        module.CanArrest=function() return true end
        local npc={valid=true}
        function npc:IsPlayer() return false end
        function npc:IsNPC() return false end
        function npc:GetPos() return Vector() end
        function npc:EyeAngles() return {} end
        function npc:EmitSound() end
        function npc:GetActiveWeapon() end
        function npc:LookupSequence(name)
            if name==sequence then return 1 end
            if name=='arrestidle' or name=='checkmalepost' then return 2 end
            return -1
        end
        function npc:SequenceDuration() return 1 end
        local target=setmetatable({npc=npc,mechanics={animator_controller=true}}, {__index=bgNPC.Actor})
        function target:HasState(state) return state=='arrest_surrender' end
        function target:RemoveAllTargets() end
        function target:RemoveAllEnemies() end
        function target:StateLock() end
        target.body={PlaySequence=function() end,
            StopSequence=function() error('arrest body released during fade') end}
        bgNPC.Actors.Get=function(ent) if ent==npc then return target end end
        local police={GetNPC=function() return npc end, GetFirstTarget=function() return npc end,
            GetBody=function() return {SetEnemy=function() end,SetAlertLevel=function() end} end,
            TargetsCount=function() return 1 end, Voice=function() end}
        component.policeActor=police
        local fades=0
        bgNPC.Util.FadeRemove=function(ent) assert(ent==npc); fades=fades+1 end
        bgNPC.States.arrest.update(police,'arrest',{})
        assert(target:HasSequence(sequence) and fades==0,'arrest animation must precede fading')
        now=now+5
        assert(target:IsSequenceFinished())
        target:ResetSequence()
        local idle=sequence=='arrestcurious' and 'arrestidle' or 'checkmalepost'
        assert(target:HasSequence(idle) and target:IsAnimationPlayed(), 'final arrest pose must survive the callback')
        assert(not target:IsSequenceFinished() and fades==1, 'hold the final pose throughout the fade')
    end
''')

refusal = realm(True)
load(refusal, 'core/sh_cvars.lua', 'systems/wanted/sh_wanted_class.lua', 'systems/arrest/sv_arrest.lua')
refusal.execute('''
    bgNPC.States={Register=function(n,_,v) bgNPC.States[n]=v end}
    setcv('bgn_arrest_mode',1); setcv('bgn_enable_wanted_mode',1)
    suspect={valid=true,alive=true,IsPlayer=function() return true end,Alive=function(self) return self.alive end,
        GetPos=function() return Vector() end}
    officer={GetFirstTarget=function(self) return self.target end,HasTeam=function() return false end,
        RemoveAllTargets=function(self) self.target=nil end,AddEnemy=function(self,v) self.enemy=v end,
        GetNPC=function() return {GetPos=function() return Vector() end} end,TargetsCount=function() return 1 end,
        SetState=function(self,v) self.state=v end}
''')
load(refusal, 'brain/fsm/states/sv_arrest.lua')
refusal.execute('''
    local arrest=bgNPC.Modules.Get('player_arrest')
    local wanted=bgNPC.Modules.Get('wanted')
    local function attempt(expired)
        arrest:RemoveTarget(suspect)
        arrest:AddTarget(suspect,officer)
        officer.target=suspect; officer.enemy=nil
        arrest:GetTarget(suspect).warningTime=now+(expired and -1 or 10)
        return arrest:GetTarget(suspect)
    end
    officer.RemoveTarget=function() end
    attempt(false)
    assert(bgNPC.States.arrest.pre_start(officer)==nil and not wanted:HasWanted(suspect))
    local component=attempt(true); component.detention=true
    assert(bgNPC.States.arrest.pre_start(officer)==nil and not wanted:HasWanted(suspect),
        'a cooperating player in detention must not become wanted when the warning time expires')
    attempt(true)
    bgNPC.States.arrest.update(officer,'arrest',{})
    assert(officer.state=='defense' and wanted:HasWanted(suspect))
    assert(officer.enemy==suspect and not officer.target)
    local record=wanted:GetWanted(suspect); record:SetLevel(3); local deadline=record.time_reset
    now=now+1; officer.target=suspect
    bgNPC.States.arrest.pre_start(officer)
    assert(wanted:GetWanted(suspect)==record and record.level==3 and record.time_reset==deadline,
        'another officer must not refresh or reset an existing wanted record')
    wanted:RemoveWanted(suspect)
    for _,setting in ipairs({'bgn_enable_wanted_mode','bgn_arrest_mode'}) do
        attempt(true); setcv(setting,0)
        bgNPC.States.arrest.pre_start(officer)
        assert(not wanted:HasWanted(suspect), 'disabled modes must not issue wanted status')
        setcv(setting,1)
    end
    attempt(true); suspect.alive=false
    bgNPC.States.arrest.pre_start(officer); assert(not wanted:HasWanted(suspect))
    suspect.alive=true
    attempt(true); bgNPC.Modes.IsPeaceful=function() return true end
    bgNPC.States.arrest.pre_start(officer); assert(not wanted:HasWanted(suspect))
    bgNPC.Modes.IsPeaceful=function() return false end
    attempt(true); bgNPC.Combat.IsIgnored=function() return true end
    bgNPC.States.arrest.pre_start(officer); assert(not wanted:HasWanted(suspect))
    bgNPC.Combat.IsIgnored=function() return false end
    arrest:RemoveTarget(suspect); officer.target=suspect
    bgNPC.States.arrest.pre_start(officer)
    assert(not wanted:HasWanted(suspect), 'a missing arrest record is not a refusal')
''')

ceasefire = realm(True)
load(ceasefire, 'systems/arrest/sv_arrest.lua')
ceasefire.execute('''
    setcv('bgn_arrest_mode',1)
    list.Set('BGN_Modules','wanted',{HasWanted=function() return false end})
    local module=bgNPC.Modules.Get('player_arrest')
    local player_target={valid=true,Alive=function() return true end,IsPlayer=function() return true end}
    local npc_target={valid=true,IsPlayer=function() return false end,IsNPC=function() return true end}
    local target=player_target
    local all={}
    local function Actor(team)
        local a={team=team,state='defense',enemy=target,npc={},alive=true}
        function a:IsAlive() return self.alive end
        function a:HasTeam(t) return self.team==t end
        function a:HasState(s) return self.state==s end
        function a:HasTarget(t) return self.target==t end
        function a:GetFirstTarget() return self.target end
        function a:RemoveTarget(t) if self.target==t then self.target=nil end end
        function a:GetNPC() return self.npc end
        function a:IsStateLock() return self.locked or false end
        function a:StateLock(v) self.locked=v end
        function a:RemoveEnemy(t)
            if self.enemy==t then
                self.enemy=nil
                if not self.locked then self.state='walk' end
            end
        end
        function a:ClearSchedule() self.cleared=true end
        a.body={GetEnemy=function() return a.enemy end}
        function a:GetBody() return self.body end
        all[#all+1]=a
        return a
    end
    local police,citizen,partner,bandit=Actor('police'),Actor('residents'),Actor('police'),Actor('bandits')
    bgNPC.Actors.GetAll=function() return all end
    local suspect
    bgNPC.Actors.Get=function(ent)
        if ent==npc_target then return suspect end
        for _,a in ipairs(all) do if a.npc==ent then return a end end
    end
    bgNPC.Combat.ResolveVehicleAttacker=function(ent) return ent end
    bgNPC.Combat.IsAttacker=function(e) return e~=nil and e.valid~=false end
    assert(module:AddTarget(target,police))
    assert(not module:IsProtected(target),'an arrest record alone must not create immunity')
    police.state='arrest'; police.target=target
    hook.Run('BGN_SetState',police,'arrest')
    assert(module:IsProtected(target))
    assert(police.state=='arrest' and not police.locked,'clearing the arresting officer must preserve its state')
    assert(not citizen.enemy and citizen.cleared and not partner.enemy and partner.cleared)
    assert(bandit.enemy==target,'hostile factions must not be disarmed by a police arrest')
    assert(hook.Run('BGN_AddActorEnemy',citizen,target)==true,'citizens must not reacquire the suspect')
    assert(hook.Run('BGN_AddActorEnemy',partner,target)==true,'police must not reacquire the suspect')
    assert(hook.Run('BGN_AddActorEnemy',bandit,target)==nil)
    local info={GetAttacker=function() return citizen.npc end,GetInflictor=function() end}
    assert(hooks.EntityTakeDamage.BGN_ArrestCeaseFire(target,info)==true,'allied bullets already fired must be stopped')
    info.GetAttacker=function() return bandit.npc end
    assert(hooks.EntityTakeDamage.BGN_ArrestCeaseFire(target,info)==nil)
    partner.state='arrest'; partner.target=target
    hook.Run('BGN_SetState',partner,'arrest')
    police.state='walk'
    assert(module:IsProtected(target),'another officer must maintain the ceasefire')
    partner.alive=false
    assert(not module:IsProtected(target),'a dead or absent officer must not leave permanent protection')
    police.state='arrest'
    module:GetTarget(target).warningTime=now-1
    assert(not module:IsProtected(target),'refusal past the warning deadline must end protection')
    module:UpdateArrest(target)
    assert(module:IsProtected(target))
    module:GetTarget(target).surrender=now
    component=module:GetTarget(target)
    component.arrested=false
    assert(not module:IsProtected(target),'confirmed escalation after a second surrender chance must end protection')
    module:RemoveTarget(target)
    assert(not module:IsProtected(target),'a completed or cancelled arrest must release protection')

    target=npc_target; suspect=Actor('bandits'); suspect.npc=target
    police.target=target; police.state='arrest'
    assert(module:AddTarget(target,police))
    hook.Run('BGN_SetState',police,'arrest')
    assert(not module:IsProtected(target),'an NPC still fighting must not be protected')
    suspect.state='arrest_surrender'
    hook.Run('BGN_SetState',police,'arrest')
    assert(module:IsProtected(target) and suspect.state=='arrest_surrender')
    suspect.state='defense'
    assert(not module:IsProtected(target),'an NPC resuming combat must end protection')
''')

# Vehicle lifecycle: a stable logical actor replaces its physical body at the seat boundary.
vehicles = realm(True)
load(vehicles, 'core/sh_util.lua')
vehicles.execute('''
    bgNPC.Actor={Helpers={}}; bgNPC.Assert={Arg=function() end}
    bgNPC.Combat.ResolveVehicleAttacker=function(e) return e end
    bgNPC.Combat.IsAttacker=function(e) return e~=nil and e.valid~=false end
    bgNPC.Combat.IsCrossfire=function() return false end
    bgNPC.Table.FindWhere=function(t,f) for k,v in ipairs(t) do if f(k,v) then return k,v end end return -1 end
    function isbool(v) return type(v)=='boolean' end
    function DamageInfo()
        local d={}
        function d:SetDamage(v) self.amount=v end
        function d:GetDamage() return self.amount end
        function d:SetAttacker(v) self.attacker=v end
        function d:GetAttacker() return self.attacker end
        function d:SetInflictor(v) self.inflictor=v end
        function d:GetInflictor() return self.inflictor end
        function d:IsDamageType() return false end
        return d
    end
    DecentVehicleDestination={}; BGN_VEHICLE={}; bgNPC.Animator={Stop=function() end}
    bgNPC.Table.HasValue=function(t,v) for _,x in ipairs(t) do if x==v then return true end end return false end
    table.HasValue=bgNPC.Table.HasValue
    function Angle(_,y) return {y=y or 0} end
    local vmeta=getmetatable(Vector())
    function vmeta:Angle() return Angle(0,0) end
    function vmeta.__mul(v,n) return Vector(v.x*n,v.y*n,v.z*n) end
    function vmeta.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
    function vmeta:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
    function vmeta:Cross(b) return Vector(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end
    function vmeta:GetNormalized() local n=self:Distance(Vector()); return Vector(self.x/n,self.y/n,self.z/n) end
    util.IsInWorld=function() return true end
    util.TraceHull=function() return {StartSolid=blocked,Hit=blocked} end
    util.TraceLine=function(t) return {Hit=true,StartSolid=exit_start_solid,HitNormal=Vector(0,0,1),HitPos=Vector(t.start.x,t.start.y,exit_floor or 0)} end
    bgNPC.Util.EntityTimer=function(ent,name,_,__,fn) timers[name]=function() fn(ent) end end
    next_uid=0
    function NewEntity(class)
        local e={valid=true,class=class,hp=37,maxhp=73,pos=Vector(),model='original.mdl',clip1=7,clip2=-1}
        function e:GetClass() return self.class end
        function e:IsPlayer() return false end
        function e:IsNPC() return self.class=='npc_citizen' end
        function e:IsNextBot() return false end
        function e:IsVehicle() return false end
        function e:EntIndex() return tostring(self) end
        function e:GetCollisionBounds() return Vector(-16,-16,0),Vector(16,16,72) end
        function e:GetSkin() return 1 end
        function e:GetModelScale() return 1 end
        function e:GetColor() return {} end
        function e:GetMaterial() return '' end
        function e:GetCollisionGroup() return 5 end
        function e:GetBodyGroups() return {} end
        function e:GetKeyValues() return {effects=self.effects} end
        function e:SetKeyValue(key,value)
            if key=='effects' then self.effects=tonumber(value) end
        end
        function e:GetModel() return self.model end
        function e:SetModel(v) self.model=v end
        function e:Health() return self.hp end
        function e:GetMaxHealth() return self.maxhp end
        function e:SetHealth(v) self.hp=v end
        function e:SetMaxHealth(v) self.maxhp=v end
        function e:GetPos() assert(self.valid,'NULL GetPos'); return self.pos end
        function e:SetPos(v) self.pos=v end
        function e:GetAngles() return {y=0} end
        function e:Clip1() return self.clip1 end
        function e:Clip2() return self.clip2 end
        function e:SetClip1(v) self.clip1=v end
        function e:SetClip2(v) self.clip2=v end
        function e:GetActiveWeapon() return self.weapon end
        function e:Remove() self.valid=false; if self.weapon then self.weapon.valid=false end end
        function e:SetNW2Bool() end
        function e:GetNWEntity() assert(self.valid,'NULL GetNWEntity'); return self.seat end
        function e:SetAngles() end
        function e:SetSkin() end
        function e:SetModelScale() end
        function e:SetColor() end
        function e:SetMaterial() end
        function e:SetCollisionGroup() end
        function e:Spawn() end
        function e:Activate() end
        return e
    end
    ents={Create=NewEntity}
    bgNPC.Body={For=function(actor,npc) return {GetEnemy=function() end,SetDisposition=function() end,SetAlertLevel=function() end,SetEnemy=function() end,GiveWeapon=function(_,class)
        npc.weapon=NewEntity(class); return npc.weapon end} end}
    function NewActor()
        next_uid=next_uid+1
        local npc=NewEntity('npc_citizen'); npc.weapon=NewEntity('weapon_pistol')
        local a=setmetatable({uid=next_uid,npc=npc,mechanics={use_vehicle=true},enemies={},targets={},enemies_always_visible={},info={}}, {__index=bgNPC.Actor})
        function a:GetNPC() return self.npc end
        function a:HasState() return false end
        function a:GetNearEnemy() return self.enemies[1] end
        function a:GetEnemy() return self.enemies[1] end
        function a:GetPos() return self.npc:GetPos() end
        function a:GetAngles() return self.npc:GetAngles() end
        function a:GetType() return 'police' end
        function a:GetData() return {} end
        function a:GetStateData() return self.state_data end
        function a:PrepareWeapon() self.prepared=true end
        function a:GetActiveWeapon() return self.npc.weapon end
        function a:Health() return IsValid(self.npc) and self.npc:Health() or self.vehicle_body and self.vehicle_body.health or 0 end
        function a:HasTeam(team) return team=='police' end
        function a:HasState(s) return self.state==s end
        function a:EqualStateGroup(g) return g=='calm' and (not self.state or self.state=='walk') end
        function a:GetReactionForDamage() return self.civilian and 'fear' or 'defense' end
        function a:SetReaction(r) self.reaction=r end
        function a:GetLastReaction() return self.reaction end
        function a:RemoveAllTargets() self.targets={} end
        function a:SetState(s) self.state=s; self.state_data={} end
        function a:EnemiesCount() return #self.enemies end
        function a:HasEnemy(e) return table.HasValue(self.enemies,e) end
        function a:IsAlive() return not self.is_removed end
        function a:CreateFakePlayerMethodsForNPC() end
        function a:AddEnemy(e) self.enemies[#self.enemies+1]=e end
        function a:Remove() self.is_removed=true; bgNPC.Actors.UnregisterActor(self) end
        bgNPC.Actors.Register(a)
        return a
    end
    function NewCar()
        local car=NewEntity('car')
        function car:IsVehicle() return true end
        function car:GetModelBounds() return Vector(-100,-50,0),Vector(100,50,80) end
        function car:GetForward() return Vector(1,0,0) end
        function car:GetRight() return Vector(0,1,0) end
        function car:GetUp() return Vector(0,0,1) end
        function car:LocalToWorld(v) return self.pos+v end
        function car:LookupAttachment() return 0 end
        function car:GetAttachment() end
        local p={car=car,passengers={}}
        function p:IsValid() return self.car.valid end
        function p:CanUse() return true end
        function p:GetVehicle() return self.car end
        function p:GetVehicleAI() return self.ai end
        function p:GetDriver() return self.driver end
        function p:GetPassengers() return self.passengers end
        function p:SetDriver(a)
            self.driver=a
            if a then self.ai=NewEntity('npc_decentvehicle'); self.passengers[#self.passengers+1]=a; return true end
            if self.ai then self.ai:Remove() end
            table.remove(self.passengers,1)
        end
        function p:RemovePassenger(a)
            for i,v in ipairs(self.passengers) do if v==a then table.remove(self.passengers,i); return end end
        end
        function p:AddPassenger(a)
            self.passengers[#self.passengers+1]=a
            return true,NewEntity('npc_decentvehicle_passenger')
        end
        BGN_VEHICLE.GetVehicleProvider=function() return p end
        return p
    end
    near_player={valid=true,pos=Vector(),Health=function() return 100 end,Alive=function() return true end,GetPos=function(self) return self.pos end}
    near_player.GetClass=function() return "player" end
    function vmeta:Length2DSqr() return self.x^2+self.y^2 end
    near_player.IsPlayer=function() return true end
    near_player.GetVehicle=function(self) return self.car end
    player.GetAll=function() return {near_player} end
''')
load(vehicles, 'api/sh_actors.lua', 'actor/components/sh_vehicle.lua', 'actor/events/sv_self_damage.lua',
     'modules/dv/sv_car_damage_reaction.lua')
vehicles.execute('''
    local p=NewCar(); local a,b=NewActor(),NewActor(); local old=a.npc
    b.enemies={old}; b.targets={old}; b.enemies_always_visible={old}; b.walkTarget=old
    a:EnterVehicle(p.car); b:EnterVehicle(p.car)
    assert(timers.bgn_actor_enter_vehicle_1 and timers.bgn_actor_enter_vehicle_2,'boarding timers are per actor')
    -- Only the driver teleports while the boarding timers are pending.
    EF_NODRAW,EF_NOSHADOW=32,16
    old.bgn_teleport_hidden=true
    old.effects=bit.bor(EF_NODRAW,EF_NOSHADOW)
    b.npc.effects=old.effects
    timers.bgn_actor_enter_vehicle_1(); timers.bgn_actor_enter_vehicle_2()
    assert(a:InVehicle() and b:InVehicle() and not old.valid)
    assert(bgNPC.Actors.Count()==2 and bgNPC.Actors.GetByUid(a.uid)==a)
    assert(b.enemies[1]==a.npc and b.targets[1]==a.npc and b.walkTarget==a.npc)
    assert(not old.isBgnActor and not old.BGN_ACTOR_OBJECT,'intentional body removal cannot unregister or kill the actor')
    assert(a.vehicle_body.health==37 and a.vehicle_body.weapons[1].clip1==7)
    blocked=true; assert(not b:ExitVehicle(true) and b:InVehicle(),'blocked exit retains the seat')
    blocked=false; local visual=b.npc
    assert(b:ExitVehicle(true) and b.npc~=visual and b.npc.class=='npc_citizen')
    assert(b.state=='defense' and b.prepared, 'an officer exits patrol ready to fight a known enemy')
    assert(b.npc.hp==37 and b.npc.weapon.clip1==7 and not b:InVehicle())
    assert(a:ExitVehicle(true) and bgNPC.Actors.GetByUid(a.uid)==a and bgNPC.Actors.Count()==2)
    assert(a.npc.effects==EF_NOSHADOW,'the teleport timer cannot restore a replacement body')
    assert(b.npc.effects==old.effects,'boarding preserves visibility owned by other addons')
    a:EnterVehicle(p.car); timers.bgn_actor_enter_vehicle_1()
    p.car.valid=false; assert(not a:ExitVehicle(true) and a.is_removed and bgNPC.Actors.Count()==1,
        'vehicle removal never resurrects a physical body')
    p=NewCar(); a=NewActor(); a:EnterVehicle(p.car); timers['bgn_actor_enter_vehicle_'..a.uid]()
    near_player.pos=Vector(800.1,0,0); p.car.maxhp=0; assert(not a:ShouldExitVehicle())
    near_player.pos=Vector(800,0,0); assert(not a:ShouldExitVehicle(), 'neutral observers do not make police dismount')
    a.targets={near_player}; a.state='arrest'
    assert(a:ShouldExitVehicle(), 'police also dismount for a nearby arrest target')
    a.state=nil; a.targets={}
    a.enemies={near_player}; assert(a:ShouldExitVehicle(), 'police dismount for a nearby actual enemy')
    local speed2=90000
    near_player.car={valid=true,GetParent=function() end,GetVelocity=function() return {LengthSqr=function() return speed2 end} end}
    assert(not a:ShouldExitVehicle(), 'police stay seated while the enemy drives away')
    speed2=0; now=100; assert(not a:ShouldExitVehicle())
    now=101; assert(not a:ShouldExitVehicle(), 'a short stop is not enough')
    now=103; a:ShouldExitVehicle(); now=105; a:ShouldExitVehicle(); now=107; a:ShouldExitVehicle()
    now=108; assert(a:ShouldExitVehicle(), 'police dismount once the enemy car stands still')
    near_player.car=nil; assert(a:ShouldExitVehicle(), 'and when the enemy leaves the car')
    near_player.pos=Vector(5000,0,0); p.car.maxhp=100; p.car.hp=20; assert(a:ShouldExitVehicle())
    p.car.hp=21; assert(not a:ShouldExitVehicle())
    a.enemies={}; near_player.pos=Vector(800,0,0)
    a:TakeVehicleDamage(1,near_player)
    assert(a.enemies[1]==near_player and a:ShouldExitVehicle(), 'actual damage still makes seated police react to their attacker')
    exit_floor=-300
    assert(not a:ExitVehicle(true) and a:InVehicle(), 'do not exit onto a lower road beneath a bridge')
    exit_floor=0
    exit_start_solid=true
    assert(not a:ExitVehicle(true) and a:InVehicle(), 'a ground trace starting inside an object is not a safe floor')
    exit_start_solid=false
    local create=ents.Create
    ents.Create=function(class) local e=create(class); if class=='prop_ragdoll' then corpse=e end; return e end
    local deaths=0
    function bgNPC.Actors.FinishVehicleDeath(actor) assert(actor.vehicle_body.dying) end
    hook.Add('OnNPCKilled','death_count',function() deaths=deaths+1 end)
    a:TakeVehicleDamage(100,near_player)
    assert(a.is_removed and deaths==1 and corpse, 'a lethal hit creates a corpse and reports one death')
    assert(corpse.model=='original.mdl' and corpse.pos.z==2 and math.abs(corpse.pos.y)==82,
        'the corpse preserves the model and is placed beside the car')
    a:TakeVehicleDamage(100,near_player); assert(deaths==1, 'death is only reported once')
    p=NewCar(); a=NewActor(); a:EnterVehicle(p.car); timers['bgn_actor_enter_vehicle_'..a.uid]()
    blocked=true; corpse=nil; a:TakeVehicleDamage(100,near_player)
    assert(a.is_removed and corpse and corpse.pos==a.npc.pos, 'a blocked exit still leaves a corpse at the seat')
''')

# Exit at the own seat's side, including actors whose collision is disabled.
vehicles.execute('''
    blocked=false
    local p=NewCar(); p.car.pos=Vector(10000,0,0)
    local a,b,c=NewActor(),NewActor(),NewActor()
    for _,actor in ipairs({a,b,c}) do
        actor:EnterVehicle(p.car); timers['bgn_actor_enter_vehicle_'..actor.uid]()
    end
    a.npc.seat=NewEntity('seat'); a.npc.seat.pos=Vector(10040,20,20)
    b.npc.seat=NewEntity('seat'); b.npc.seat.pos=Vector(10040,-20,20)
    c.npc.seat=NewEntity('seat'); c.npc.seat.pos=Vector(10040,-20,20)
    assert(a:ExitVehicle(true) and a.npc.pos==Vector(10040,82,2), 'driver exits next to the driver seat')
    assert(b:ExitVehicle(true) and b.npc.pos==Vector(10040,-82,2), 'passenger exits at its own side')
    assert(c:ExitVehicle(true) and c.npc.pos~=b.npc.pos and c.npc.pos.y<0,
        'a second exit cannot overlap an actor even when the physics trace misses it')
    p=NewCar(); p.car.pos=Vector(20000,0,0); a=NewActor()
    a:EnterVehicle(p.car); timers['bgn_actor_enter_vehicle_'..a.uid]()
    a.npc.seat=NewEntity('seat'); a.npc.seat.pos=Vector(20040,-20,20)
    p.car.Exitpoints={'far_door','own_door'}
    function p.car:LookupAttachment(name) return name end
    function p.car:GetAttachment(name)
        return {Pos=name=='own_door' and Vector(20040,-90,0) or Vector(20040,90,0)}
    end
    assert(a:ExitVehicle(true) and a.npc.pos==Vector(20040,-90,2), 'prefer the nearest model exit attachment')
    p=NewCar(); p.car.pos=Vector(30000,0,0); a=NewActor()
    a:EnterVehicle(p.car); timers['bgn_actor_enter_vehicle_'..a.uid]()
    a.npc.seat=NewEntity('seat'); a.npc.seat.pos=Vector(30020,40,20)
    function a.npc:GetVehicleForward() return Vector(0,1,0) end
    assert(a:ExitVehicle(true) and a.npc.pos==Vector(30132,40,2),
        'side and clearance follow DV vehicle orientation when model forward differs')
    p=NewCar(); p.car.pos=Vector(40000,0,0); a=NewActor()
    a:EnterVehicle(p.car); timers['bgn_actor_enter_vehicle_'..a.uid]()
    a.npc.seat=NewEntity('seat'); a.npc.seat.pos=Vector(40040,-20,20)
    local trace=util.TraceHull
    util.TraceHull=function(t) return {Hit=t.start.y<0,StartSolid=false} end
    assert(a:ExitVehicle(true) and a.npc.pos.y==82, 'use the opposite side when the own side is blocked')
    util.TraceHull=trace
''')

# Actor health forwards to the attached body and safely handles missing methods.
for server_realm in (True, False):
    health = realm(server_realm)
    load(health, 'core/sh_class.lua', 'actor/sh_actor.lua')
    health.execute('''
        local npc={valid=true,Health=function() return 37 end,GetMaxHealth=function() return 73 end}
        local actor=setmetatable({npc=npc},bgNPC.Actor)
        assert(actor:Health()==37 and actor:GetHealth()==37 and actor:GetMaxHealth()==73)
        actor.npc={valid=true,Health=function() return 9 end,GetMaxHealth=function() return 99 end}
        assert(actor:GetHealth()==9 and actor:GetMaxHealth()==99, 'rebinding reads the current NPC or NextBot')
        actor.npc={valid=true,Health=false,GetMaxHealth=123}
        assert(actor:Health()==0 and actor:GetHealth()==0 and actor:GetMaxHealth()==0,
            'missing or non-callable health methods return zero')
        actor.vehicle_body={health=12,max_health=80}
        assert(actor:GetHealth()==12 and actor:GetMaxHealth()==80, 'stored vehicle body supplies missing health methods')
        actor.npc=npc
        assert(actor:GetHealth()==37 and actor:GetMaxHealth()==73, 'valid entity methods take priority over stored values')
        npc.valid=false
        assert(actor:Health()==12 and actor:GetMaxHealth()==80, 'a missing vehicle visual retains stored character health')
        actor.vehicle_body=nil; actor.npc=nil
        assert(actor:GetHealth()==0 and actor:GetMaxHealth()==0, 'an absent body returns zero')
    ''')

# Medics read both their own and their partner's health through the actor API.
medics = realm(True)
load(medics, 'core/sh_class.lua', 'actor/sh_actor.lua', 'systems/sv_medics.lua')
medics.execute('''
    local npc={valid=true,Health=function() return 100 end,GetMaxHealth=function() return 100 end}
    local partner=setmetatable({npc=npc,IsAlive=function() return true end,InVehicle=function() return false end,
        HasState=function() return false end,SetState=function(self,s) self.state=s end},bgNPC.Actor)
    local actor=setmetatable({npc=npc,GetType=function() return 'medic' end,medic_partner=partner},bgNPC.Actor)
    actor.medic_call={medic=actor}
    bgNPC.Actors.Get=function() return actor end
    local attacker={IsPlayer=function() return true end}
    hooks.BGN_PreReactionTakeDamage.BGN_Medics_Attacker(attacker,npc)
    assert(partner.state=='brawl', 'a healthy partner protects the medic performing a revival')
    partner.state=nil; partner.Health=function() return 20 end
    hooks.BGN_PreReactionTakeDamage.BGN_Medics_Attacker(attacker,npc)
    assert(partner.state==nil, 'a wounded partner must not be sent to fight')
''')

# Run the actual entry point with the real directory order and module registration.
startup = realm(True)
startup.execute('''
    resource={AddWorkshop=function() end}; AddCSLuaFile=function() end
    bgNPC.Config={SaveDefaults=function() end}
    list.Set('', 'wanted', {AddWanted=function() wanted_added=true end})
    list.Set('', 'player_arrest', nil)
''')
def startup_find(pattern, _realm):
    folder = ROOT / pattern.removeprefix('background_npcs_core/').removesuffix('/*')
    if not folder.is_dir():
        return startup.table(), startup.table()
    return (startup.table_from(sorted(p.name for p in folder.iterdir() if p.is_file())),
            startup.table_from(sorted(p.name for p in folder.iterdir() if p.is_dir())))

def startup_include(path):
    path = path.removeprefix('background_npcs_core/')
    if path == 'systems/arrest/sv_arrest.lua':
        load(startup, path)

startup.globals().file.Find = startup_find
startup.globals().include = startup_include
load(startup, 'sh_init.lua')
startup.execute('''
    local npc={valid=true,GetPos=function() return Vector() end,Health=function() return 100 end,GetMaxHealth=function() return 100 end}
    local actor={data={team={'residents'}},IsAlive=function() return true end,IsCivilian=function() return true end,HasTeam=function() return false end,
        GetNPC=function() return npc end,SetTeam=function(self,t) self.team=t end}
    local victim={GetNPC=function() end,HasTeam=function() return true end}
    bgNPC.Actors.Get=function() return actor end
    bgNPC.Actors.GetInRadius=function() return {} end
    assert(not (hooks.BGN_OnKilledActor and hooks.BGN_OnKilledActor.BGN_Offender), 'ordinary kills have no offender-conversion hook')
    assert(actor.data.team[1]=='residents' and not wanted_added, 'ordinary kills keep resident protection')
''')

# Vehicle hits use the same reactions and witness hook as hits on foot.
vehicle_vision = realm(True)
vehicle_vision.execute('''
    ENT={}; bgNPC.Assert={Arg=function() end}
    local vec=getmetatable(Vector())
    function vec.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
    function vec:Length() return math.sqrt(self.x^2+self.y^2+self.z^2) end
    function vec:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
    car={valid=true,GetParent=function() end}; target_car={valid=true,GetParent=function() end}; wall={valid=true}
    watcher={valid=true,vehicle_provider={GetVehicleAI=function() return driver end},
        GetForward=function() return Vector(1,0,0) end,IsPlayer=function() return false end,
        EyePos=function() return Vector() end, Health=function() return 100 end}
    driver={valid=true,GetVehicleForward=function() return Vector(0,1,0) end}
    target={valid=true,Health=function() return 100 end,IsPlayer=function() return false end,
        OBBCenter=function() return Vector() end, LocalToWorld=function() return Vector(0,100,0) end,
        WorldSpaceCenter=function() return Vector(0,100,0) end}
    bgNPC.Actors.Get=function(e)
        if e==watcher then return {GetVehicle=function() return car end} end
        if e==target then return {GetVehicle=function() return target_car end} end
    end
    util.TraceLine=function(data)
        assert(data.filter[1]==watcher and data.filter[2]==car, 'the own chassis must not hide a seated witness')
        return {Hit=true,Entity=hit or target}
    end
''')
load(vehicle_vision, '../entities/npc_decentvehicle_passenger/shared.lua', 'core/sh_util.lua', 'api/sh_vision.lua')
vehicle_vision.execute('''
    watcher.GetVehicleForward=ENT.GetVehicleForward
    -- The method used by DV's playermeta.lua on passengers.
    function watcher:GetAimVector() return self:GetVehicleForward() end
    assert(watcher:GetAimVector()==Vector(0,1,0), 'passenger view uses the driver vehicle orientation')
    assert(bgNPC.Util.CanSeeEntity(watcher,target,true))
    assert(bgNPC.Vision.HasLineOfSight(watcher,target))
    hit=target_car
    assert(bgNPC.Util.CanSeeEntity(watcher,target,true) and bgNPC.Vision.HasLineOfSight(watcher,target),
        'seeing a victim chassis counts as seeing its occupant')
    hit=wall; wall.IsVehicle=function() return false end
    assert(not bgNPC.Util.CanSeeEntity(watcher,target,true) and not bgNPC.Vision.HasLineOfSight(watcher,target),
        'walls still block seated witnesses')
    driver.valid=false
    assert(watcher:GetAimVector()==Vector(1,0,0), 'passenger view survives driver removal')
''')

load(vehicles, 'actor/events/sv_damage_reaction.lua')
vehicles.execute('''
    bgNPC.Combat.CanWitness=function() return true end
    bgNPC.Modes.IsFriend=function() return false end
    bgNPC.Modules.Get('player_arrest').RecordDamage=function() end
''')
load(vehicles, 'systems/sv_first_attacker_found.lua')
vehicles.execute('''
    blocked=false
    list.Set('', 'wanted', {HasWanted=function() return false end})
    bgNPC.Combat.ResolveEnemy=function(_,target,attacker) return attacker end
    local p=NewCar(); local victim=NewActor(); local witness=NewActor()
    victim.civilian=true
    function victim:HasTeam() return false end
    function witness:GetReactionForProtect() return 'defense' end
    bgNPC.Actors.GetInRadius=function() return {witness} end
    victim:EnterVehicle(p.car); timers['bgn_actor_enter_vehicle_'..victim.uid]()
    local wcar=NewCar()
    witness:EnterVehicle(wcar.car); timers['bgn_actor_enter_vehicle_'..witness.uid]()
    local hit=DamageInfo(); hit:SetDamage(10); hit:SetAttacker(near_player); hit:SetInflictor(near_player)
    bgNPC.DVCars={p}
    hook.Run('EntityTakeDamage',p.car,hit)
    assert(victim.state=='fear' and victim.enemies[1]==near_player, 'seated civilians remember the attacker')
    assert(witness.state=='defense' and witness.enemies[1]==near_player, 'seated police witness an attack on another car')
    if victim:InVehicle() then assert(victim:ExitVehicle(true)) end
    assert(victim.enemies[1]==near_player and victim.state=='fear',
        'exit retains the reaction and attacker')
    bgNPC.Actors.GetInRadius=function() return {} end
    local seated=witness.npc; local hp=witness:Health()
    assert(hook.Run('EntityTakeDamage',seated,hit)==true)
    assert(witness:Health()==hp-10, 'direct occupant hits apply damage exactly once')
    hooks.BGN_PreReactionTakeDamage={block=function() return true end}
    witness:TakeVehicleDamage(10,near_player)
    assert(witness:Health()==hp-10, 'damage cancellation is respected in a seat')
    hooks.BGN_PreReactionTakeDamage=nil
    witness:TakeVehicleDamage(0,near_player)
    assert(witness:Health()==hp-10, 'zero damage is ignored')
''')

# Run the actual traffic task and attached Think with a stationary car.
traffic = realm(True)
traffic.execute('''
    local vec=getmetatable(Vector())
    function vec.__mul(v,n) return Vector(v.x*n,v.y*n,v.z*n) end
    function vec:LengthSqr() return self:DistToSqr(Vector()) end
    function vec:GetNormalized() local n=math.sqrt(self:LengthSqr()); return Vector(self.x/n,self.y/n,self.z/n) end
    function vec:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
    function vec.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
    math.Rand=function(a,b) return (a+b)/2 end
    bgNPC.Tasks={Add=function(_,fn) traffic_task=fn end}
    ents={FindInSphere=function() return {} end}
    car={valid=true,isBgnVehicle=true,pos=Vector(),velocity=Vector(),BoundingRadius=function() return 100 end,
        WorldSpaceCenter=function(self) return self.pos end,
        GetPos=function(self) return self.pos end,GetVelocity=function(self) return self.velocity end}
    ai={valid=true,v=car,WaitUntilNext=0,Emergency=0,Preference={StopAtTL=true},Waypoint={Target=Vector(500,0,0)},Trace={Hit=false},
        GetVehicleForward=function() return Vector(1,0,0) end,
        Think=function() end,DoTrace=function() end,IsValidVehicle=function() return true end,
        GetMaxSteeringAngle=function() return 30 end,AtTrafficLight=function(self) return self.red end,
        SetHorn=function(self,on) self.horn=on; if on then self.honks=(self.honks or 0)+1 end end}
    bgNPC.DVCars={{GetVehicle=function() return car end,GetVehicleAI=function() return ai end,GetDriver=function() end}}
    function ErrorNoHalt(err) error(err) end
''')
load(traffic, 'modules/dv/sv_vehicle_traffic.lua')
traffic.execute('''
    local trace=ai.DoTrace
    bgNPC.VehicleTraffic.Attach(ai)
    assert(ai.DoTrace==trace, 'keep DV trace cadence: its clear-road permission expires after 0.1 seconds')
    local task=coroutine.create(traffic_task)
    local function step(t)
        now=t
        local ok,err=coroutine.resume(task,function() end,coroutine.yield,function() end)
        assert(ok,err)
        ai:Think()
    end
    step(100)
    ai.bgnTraffic.nextPlan=200 -- isolate horn timing from maneuver planning
    step(103); assert(not ai.horn, 'standing on an empty road is not a reason to honk')
    ai.Trace={Hit=true,HitWorld=true,Entity={valid=true,IsVehicle=function() return false end}}
    step(103.1); assert(not ai.horn, 'do not honk at world geometry')
    ai.Trace={Hit=true,Entity={valid=true,IsVehicle=function() return true end}}; car.velocity=Vector(30,0,0)
    step(103.2); assert(not ai.horn, 'normal movement must not trigger the stuck horn')
    car.velocity=Vector(); step(106.3)
    assert(ai.horn and ai.honks==1, 'a stalled car may ask a real blocker to move')
    ai.bgnTraffic.nextPlan=200
    now=106.46; ai:Think(); assert(not ai.horn, 'a honk is a short pulse')
    step(107); assert(ai.honks==1, 'do not repeat honks every traffic update')
    step(109.4); assert(ai.honks==1, 'the old three-second cycle must not repeat')
    ai.red=true; step(110); assert(not ai.horn, 'a red light cancels the horn')
    ai.red=false; ai.WaitForCaller=true; step(111); assert(not ai.horn)
    ai.WaitForCaller=false; ai.WaitUntilNext=113; step(112); assert(not ai.horn)
    ai.WaitUntilNext=0
    -- Suppress path planning while advancing the cooldown clock.
    ai.bgnTraffic.nextPlan=200
    step(117.31); assert(ai.horn and ai.honks==2, 'a persistent blocker may be reminded after the longer pause')
    ai.StopDriving=function(self) self.throttle=0 end
    ai.DoLights=function() end; ai.SetDriverPosition=function() end; ai.NextThink=function() end
    ai.bgnTraffic.mode='planning'; ai.Trace={Hit=false}; ai:Think()
    assert(ai.bgnTraffic.mode=='planning' and ai.throttle==0, 'planning holds until a path is ready')
    ai.bgnTraffic.mode='maneuver'; ai:Think()
    assert(not ai.bgnTraffic.mode, 'a cleared road immediately returns control to DV')
    ai.bgnTraffic.geometry={ride=20}
    local from={Target=Vector(100,100,-20),Neighbors={2}}
    local to={Target=Vector(-200,100,-20),Neighbors={}}
    DecentVehicleDestination={Waypoints={from,to,
        {Target=Vector(100,200,-20),Neighbors={4}}, {Target=Vector(300,200,-20),Neighbors={}},
        {Target=Vector(100,100,100),Neighbors={6}}, {Target=Vector(-200,100,100),Neighbors={}}},
        WaypointAvailable=function() return true end}
    local lanes=bgNPC.VehicleTraffic.AlternateLanes(ai)
    assert(#lanes==1 and lanes[1].from==from and lanes[1].to==to,
        'fallback selects another direction on the same road level, not the current lane or bridge')
    ai.bgnTraffic.rejectedLanes={[to]=now+30}
    assert(#bgNPC.VehicleTraffic.AlternateLanes(ai)==0, 'do not immediately retry a lane whose maneuver failed')
    ai.bgnTraffic.rejectedLanes[to]=now-1
    assert(#bgNPC.VehicleTraffic.AlternateLanes(ai)==1, 'a failed lane can be retried after its cooldown')
    DecentVehicleDestination.WaypointAvailable=function() return false end
    assert(#bgNPC.VehicleTraffic.AlternateLanes(ai)==0, 'lane changes respect DV waypoint access')
    math.Clamp=function(v,a,b) return math.max(a,math.min(b,v)) end
    ai.GetVehicleRight=function() return Vector(0,-1,0) end
    ai.SetSteering=function(self,v) self.steering=v end
    ai.SetThrottle=function(self,v) self.throttle=v end
    ai.SetHandbrake=function() end
    now=150; ai.Trace={Hit=true}
    ai.bgnTraffic={mode='maneuver',path={{pos=Vector(-50,-100,0),dir=-1}},index=1,
        geometry={wheelbase=100},nextSafety=200}
    ai:Think()
    assert(ai.steering>0 and ai.throttle<0, 'reverse pure pursuit keeps curvature and reverses travel direction')
    ai.bgnTraffic.path[1]={pos=Vector(50,-100,0),dir=1}; ai:Think()
    assert(ai.steering>0 and ai.throttle>0, 'forward pursuit retains the normal steering sign')
    ai.bgnTraffic.mode='maneuver'; ai.Trace={Hit=false}; ai.TraceWaypoint={Hit=true}
    ai:Think()
    assert(ai.bgnTraffic.mode=='maneuver', 'a blocked waypoint trace still requires recovery when the forward trace is clear')
    ai.TraceWaypoint.Hit=false; ai:Think()
    assert(not ai.bgnTraffic.mode, 'release control only after both native DV traces clear')
    ai.bgnTraffic={mode='maneuver',lane={},path={{pos=Vector(50,-100,0),dir=1}},index=1}
    car.pos=Vector(90,-100,0); ai:Think()
    assert(ai.bgnTraffic.index==2, 'a passed nearby path point must not make the car circle back')
    local lane={}
    ai.bgnTraffic={mode='maneuver',lane=lane,index=1,
        path={{pos=car.pos,dir=-1},{pos=Vector(200,-100,0),dir=1}}}
    car.velocity=Vector(20,0,0); ai:Think()
    assert(ai.bgnTraffic.mode=='maneuver' and not ai.bgnTraffic.retryLane, 'brake before changing travel direction')
    car.velocity=Vector(); ai:Think()
    assert(ai.bgnTraffic.retryLane==lane and not ai.bgnTraffic.mode, 'replan a cusp from the stopped physical pose')
    ai:Think(); assert(ai.throttle==0, 'hold the brake while the traffic task prepares the new plan')
''')

returning = realm(True)
return_source = (ROOT / 'modules/dv/sv_return_to_vehicle.lua').read_text(encoding='utf-8-sig')
returning.execute(return_source.split("local function CanUseCar", 1)[0] + '\nNearForReturn=IsAnyoneNear')
returning.execute('''
    local bystander={valid=true,Alive=function() return true end,GetPos=function() return Vector() end}
    player.GetAll=function() return {bystander} end
    local a={enemies={},HasTeam=function() return true end}
    assert(not NearForReturn(a,Vector()), 'a neutral nearby observer does not strand police on foot')
    a.enemies={bystander}; assert(NearForReturn(a,Vector()), 'an actual nearby enemy delays return')
    a.enemies={}; a.HasTeam=function() return false end
    assert(NearForReturn(a,Vector()), 'civilian return keeps its player-distance rule')
''')

rendering = realm(False)
rendering.execute('''
    setcv('bgn_cl_field_view_optimization',1)
    function tobool(v) return tonumber(v)~=0 end
    function RenderNPC(in_car,owned)
        local n={valid=true,hidden=true,bgn_render_optimization=owned}
        function n:Health() return 100 end
        function n:GetNW2Bool() return in_car end
        function n:SetNoDraw(v) self.hidden=v end
        n.bgn_hidden_weapon={valid=true,hidden=true,SetNoDraw=n.SetNoDraw,GetOwner=function() return n end}
        function n:GetActiveWeapon() return self.bgn_hidden_weapon end
        return n
    end
    seated=RenderNPC(true,true); culled=RenderNPC(false,true); other=RenderNPC(false,false); newspaper=RenderNPC(false,true)
    newspaper_weapon=newspaper.bgn_hidden_weapon
    seated_weapon=seated.bgn_hidden_weapon; culled_weapon=culled.bgn_hidden_weapon
    bgNPC.Actors.GetAllNPCs=function() return {seated,culled,other,newspaper} end
    bgNPC.Actors.Get=function(npc) if npc==newspaper then return {carry_visual='newspaper'} end end
''')
# Only the settings callback is needed here; the task below uses GMod's continue.
render_source = (ROOT / 'systems/cl_render_optimization.lua').read_text(encoding='utf-8-sig')
rendering.execute(render_source.split('bgNPC.Tasks.Add', 1)[0])
rendering.execute('''
    setcv('bgn_cl_field_view_optimization',0)
    assert(seated.hidden and seated_weapon.hidden,'disabling culling must not reveal actors or weapons inside cars')
    assert(not culled.hidden and not culled_weapon.hidden,'disabling culling must restore both NPC and weapon')
    assert(other.hidden,'culling must not clear hiding owned by another system')
    assert(not newspaper.hidden and newspaper_weapon.hidden,'disabling culling must keep the newspaper driving parcel hidden')
''')

speech = realm(False)
speech.execute('''
    bgNPC.cfg.replics={conv_greet={'hello','reply'},police_arrest_order={'down'}}
    bgNPC.cfg.replics_language='english'
    played={}
    local npc={valid=true,EmitSound=function(self,path,level,pitch,volume,channel)
        assert(channel==CHAN_VOICE and level==70 and pitch==100 and volume==1)
        played[#played+1]=path
    end}
    speaker={GetNPC=function() return npc end,HasTeam=function() return false end,
        GetGenderByModel=function() return 'female' end}
    CHAN_VOICE=2
    bgNPC.Actors.GetByUid=function() return speaker end
''')
load(speech, 'actor/sh_voice_clips.lua', 'actor/cl_actor_voice.lua')
speech.execute('''
    for _,language in ipairs({'english','russian'}) do
        for index=7,8 do
            assert(bgNPC.GetVoiceClip(language,'fear',index,false)=='ambient/voices/m_scream1.wav')
            assert(bgNPC.GetVoiceClip(language,'fear',index,true)=='ambient/voices/f_scream1.wav')
        end
    end
    local clip='background_npcs/vo/english/conv_greet/1_f.ogg'
    files['sound/'..clip]='audio'
    for _,value in ipairs({1,2}) do
        setcv('bgn_cl_voices',value)
        assert(bgNPC.VoicePlay(speaker,'conv_greet',1))
        assert(played[#played]==clip,'both current and saved classic settings must play our conversation clip')
    end
    assert(not bgNPC.VoicePlay(speaker,'conv_greet',2),'missing conversation clips must not substitute unrelated HL2 speech')
    received.bgn_actor_voice.f(nil,1,'police_arrest_order','npc/metropolice/vo/getdown.wav')
    assert(played[3]=='npc/metropolice/vo/getdown.wav','individual events retain their configured fallback')
    setcv('bgn_cl_voices',0)
    assert(not bgNPC.VoicePlay(speaker,'conv_greet',1) and #played==3,'muting must still work')
''')
sync = realm(False)
sync.execute('''
    bgNPC.Assert={Arg=function() end}
    bgNPC.Table.HasValue=function(t,v) for _,x in ipairs(t) do if x==v then return true end end return false end
    function SyncEntity() return {valid=true,EntIndex=function(self) return tostring(self) end} end
    bgNPC.Actor={Create=function(npc,kind,uid)
        local a={uid=uid,npc=npc,kind=kind,mechanics={},enemies={},targets={},enemies_always_visible={},
            GetNPC=function(self) return self.npc end,GetType=function(self) return self.kind end,
            SetName=function() end,SetGender=function() end,SyncState=function(self,v) self.state=v end,
            RemoveActor=function(self) self.is_removed=true; bgNPC.Actors.UnregisterActor(self) end}
        return a
    end}
''')
load(sync, 'api/sh_actors.lua', 'actor/sync/cl_sync.lua')
sync.execute('''
    assert(received.bgn_actor_sync_data.opts.wait_entities)
    local first,second=SyncEntity(),SyncEntity()
    received.bgn_actor_sync_data.f(nil,17,{state='walk'},{npc=first,actor_type='police',entity_generation=0},1)
    local a=bgNPC.Actors.GetByUid(17)
    assert(a and a.kind=='police' and a.state=='walk','state sync recovers missed registration')
    received.bgn_actor_sync_data.f(nil,17,{state='walk'},{npc=second,actor_type='police',entity_generation=1},2)
    assert(bgNPC.Actors.GetByUid(17)==a and a.npc==second and bgNPC.Actors.Count()==1,'rebind retains identity without duplicate population')
    received.bgn_add_actor_from_client.f(nil,first,'police',17,nil,0)
    assert(a.npc==second,'late initial packet cannot revive the deleted body')
    second.valid=false; bgNPC.Actors.ClearRemoved()
    assert(bgNPC.Actors.GetByUid(17)==a,'a missing client body does not retire the server-owned identity')
    local third=SyncEntity()
    received.bgn_actor_sync_data.f(nil,17,{state='walk'},{npc=third,actor_type='police',entity_generation=2},3)
    assert(bgNPC.Actors.GetByUid(17)==a and a.npc==third,'identity survives a gap between entity packets')
    received.bgm_update_death_actors_on_client.f(nil,second,17)
    received.bgn_actor_sync_data.f(nil,17,{},{npc=second,actor_type='police',entity_generation=1},4)
    assert(not bgNPC.Actors.GetByUid(17),'late state sync cannot resurrect a removed actor')
    received.bgn_actor_sync_data.f(nil,18,{state='walk'},{npc=SyncEntity(),actor_type='police',entity_generation=0},10)
    local b=bgNPC.Actors.GetByUid(18)
    received.bgn_actor_sync_data.f(nil,18,{state='run'},nil,12)
    assert(b.state=='run','dynamic-only packet updates a known actor')
    received.bgn_actor_sync_data.f(nil,18,{state='idle'},{npc=SyncEntity(),actor_type='police',entity_generation=1},11)
    assert(b.state=='run','a delayed static packet keeps the newer dynamic part')
    received.bgn_actor_sync_data.f(nil,99,{state='run'},nil,13)
    assert(not bgNPC.Actors.GetByUid(99),'dynamic-only packet never creates an actor')
''')

sync_server = realm(True)
load(sync_server, 'core/sh_util.lua')
sync_server.execute('''
    local function ser(t) local keys={} for k,v in pairs(t) do keys[#keys+1]=tostring(k)..'='..tostring(v) end table.sort(keys) return table.concat(keys,',') end
    bgNPC.Net.Serialize=ser; util.CRC=function(s) return s end
    bgNPC.States={GetGroup=function() return 'calm' end}
    bgNPC.Tasks.Add=function(_,f) sync_task=f end
    ply={valid=true,bgn_ready=true,TestPVS=function() return true end}
    player.GetHumans=function() return {ply} end
    actors={}
    for i=1,20 do
        local npc={valid=true,GetNoDraw=function() return false end}
        actors[i]={uid=i,state='walk',sync_players_hash={},IsAlive=function() return true end,GetNPC=function() return npc end,
            GetType=function() return 'citizen' end,GetName=function() return 'n' end,GetGender=function() return 'male' end,
            GetState=function(self) return self.state end,InVehicle=function() return false end,HasState=function() return false end}
    end
    bgNPC.Actors.GetAll=function() return actors end
''')
load(sync_server, 'actor/sync/sv_sync.lua')
sync_server.execute('''
    local co=coroutine.create(sync_task)
    local function step() assert(coroutine.resume(co,function() coroutine.yield('tick') end,function() coroutine.yield('wait') end,function() end)) end
    step(); assert(#sent==8,'sends are capped per tick')
    step(); step(); assert(#sent==20,'the burst finishes on later ticks')
    for i=1,20 do assert(sent[i][5],'first sight carries the static part') end
    sent={}; step(); assert(#sent==0,'nothing changed, nothing sent')
    actors[3].state='run'; step()
    assert(#sent==1 and sent[1][3]==3 and sent[1][4].state=='run' and sent[1][5]==nil,'a change sends only the dynamic part')
    assert(sent[1][6]>20,'sequence numbers grow')
''')

medics = realm(True)
medics.execute('''
    function table.Empty(t) for k in pairs(t) do t[k]=nil end end
    setcv('bgn_medic_danger_time',60); setcv('bgn_medic_danger_radius',1500)
    bgNPC.CVars={IsRegistered=function(name) return name=='bgn_medic_danger_time' or name=='bgn_medic_danger_radius' end}
''')
load(medics, 'core/sh_util.lua', 'config/sh_main.lua', 'config/sh_config.lua', 'config/actors/sh_medic.lua')
medics.execute('''
    local medic_config=bgNPC.cfg.actors.medic
    bgNPC.Config={IsTypeActive=function() return true end,GetTypeLimit=function() return 0 end,
        GetActor=function(kind) return kind=='medic' and medic_config or {} end}
    bgNPC.Combat.ResolveVehicleAttacker=function(ent) return ent end
    bgNPC.Combat.IsAttacker=function(e) return e~=nil and e.valid~=false end
    function Person(pos)
        return {valid=true,pos=pos or Vector(),hp=100,IsPlayer=function() return false end,Health=function(self) return self.hp end,
            GetPos=function(self) return self.pos end,GetModel=function() return 'model' end,
            GetSkin=function() return 0 end,GetMaxHealth=function() return 100 end}
    end
    function Actor(npc,kind)
        local config=bgNPC.Config.GetActor(kind or 'medic')
        return {GetNPC=function() return npc end,GetType=function() return kind or 'medic' end,
            GetData=function() return config end,
            InVehicle=function() return false end,IsAlive=function() return npc.hp>0 end,
            HasState=function() return false end,EqualStateGroup=function() return false end,GetPos=function() return npc.pos end,
            StopWalk=function(self) self.stopped=true end,
            GetBody=function(self) return {StopMoving=function() self.body_stopped=true end} end}
    end
    function KillActor(actor, attacker)
        hook.Run('BGN_OnKilledActor',actor,attacker)
    end
    killer=Person(); second_killer=Person()
    victim=Actor(Person()); other_victim=Actor(Person(Vector(4000,0,0)))
    find_requests=0; free_medics={}
    bgNPC.Actors.GetByType=function() find_requests=find_requests+1; return free_medics end
    bgNPC.Actors.GetNPCsByType=function() return {} end
    bgNPC.Actors.Count=function() return 0 end
    bgNPC.States={Register=function(n,_,v) bgNPC.States[n]=v end}
''')
load(medics, 'systems/sh_spawn_danger.lua', 'systems/sv_spawn_danger.lua', 'systems/sv_medics.lua', 'brain/fsm/states/sv_medic_revive.lua')
medics.execute("bgNPC.Vision.ActorsThatSee=function() return true,{{HasTeam=function() return true end}} end")
medics.execute('''
    local m=bgNPC.Medics
    local death=KillActor
    death(victim,killer)
    assert(m.IsBlocked(Vector()) and m.IsBlocked(Vector(1500,0,0)))
    assert(not m.IsBlocked(Vector(1501,0,0)))
    local spawn=hooks.BGN_OnValidSpawnActor.BGN_SpawnDanger
    assert(spawn('medic',bgNPC.Config.GetActor('medic'),nil,Vector())==true)
    assert(spawn('citizen',bgNPC.Config.GetActor('citizen'),nil,Vector())==nil)
    assert(spawn('medic',bgNPC.Config.GetActor('medic'),nil,Vector(1501,0,0))==nil)
    local call=m.calls[1]
    local responder,partner=Actor(Person()),Actor(Person())
    call.medic=responder; call.partner=partner
    responder.medic_call=call; partner.medic_call=call
    responder.drive_target_pos=call.pos; partner.drive_target_pos=call.pos
    timers.BGN_MedicsDispatch()
    assert(not call.medic and not call.partner and not call.closed and find_requests==0)
    for _,a in ipairs({responder,partner}) do
        assert(not a.medic_call and not a.drive_target_pos and a.stopped and a.body_stopped)
    end
    call.ragdoll={valid=true,Remove=function() error('blocked revival must preserve the body') end}
    m.Revive(call)
    responder.state_data={call=call,give_up=now+40,revive_end=now-1}
    responder.GetStateData=function(self) return self.state_data end
    responder.StopStaticSequence=function(self) self.animation_stopped=true end
    responder.RandomState=function(self) self.left=true end
    call.medic=responder
    bgNPC.States.medic_revive.update(responder)
    assert(responder.animation_stopped and responder.left and not call.done,
        'a medic must abandon revival immediately, before the dispatch timer catches up')
    call.medic=nil
    now=159.99; assert(m.IsBlocked(Vector()))
    now=160; assert(not m.IsBlocked(Vector()), 'time alone must lift the restriction')
    free_medics={responder}; timers.BGN_MedicsDispatch()
    assert(call.medic==responder, 'a pending call must become available again')

    death(victim,killer); death(other_victim,second_killer)
    hooks.PlayerDeath.BGN_SpawnDanger(killer)
    assert(not m.IsBlocked(Vector()), 'death event must release a player even if already respawned')
    assert(m.IsBlocked(Vector(4000,0,0)), 'another killer must keep its own restriction')
    death(Actor(second_killer,'gangster'),killer)
    assert(not m.IsBlocked(Vector(4000,0,0)), 'actor/NextBot death must release its restriction')
    death(victim,killer); hooks.OnNPCKilled.BGN_SpawnDanger(killer)
    assert(not m.IsBlocked(Vector()), 'ordinary NPC death must also lift the restriction')
    death(victim,killer); death(victim,second_killer)
    hooks.PlayerDeath.BGN_SpawnDanger(killer)
    assert(m.IsBlocked(Vector()), 'overlapping areas from other killers remain blocked')
    hook.Run('PostCleanupMap')
    assert(not m.IsBlocked(Vector()) and #m.calls==0)
    victim.InVehicle=function() return true end
    death(victim,killer)
    assert(m.IsBlocked(Vector()) and #m.calls==0, 'medics killed in cars must also create a danger area')
    hook.Run('PostCleanupMap')
    setcv('bgn_medic_danger_time',0); death(victim,killer)
    setcv('bgn_medic_danger_time',60)
    assert(not m.IsBlocked(Vector()), 'disabled restriction must not accumulate new areas')
''')
# Isolate the vehicle spawn entry point; the unrelated boarding loop uses GMod's continue.
vehicle_spawn_source = (ROOT / 'spawner/sv_dv_spawner.lua').read_text(encoding='utf-8-sig')
medics.execute('function bgNPC:SpawnVehicleWithActor' + vehicle_spawn_source.split(
    'function bgNPC:SpawnVehicleWithActor', 1)[1])
medics.execute('''
    setcv('bgn_enable_dv_support',1)
    DecentVehicleDestination={Waypoints={{}}}
    player.GetCount=function() return 1 end
    player.GetAll=function() return {killer} end
    bgNPC.Table.Random=function(t) return t[1] end
    function Angle() return {} end
    FindSpawnLocation=function() return {pos=Vector(),ang={}} end
    bgNPC.Util.VehicleClassExists=function(class) return class=="ambulance" end
    local medic=Actor(Person())
    medic.GetData=function() return {vehicles={'ambulance'}} end
    local spawned=0
    bgNPC.SpawnVehicle=function() spawned=spawned+1 end
    KillActor(victim,killer)
    assert(bgNPC:SpawnVehicleWithActor(medic,true)==false and spawned==0,
        'an ambulance must not teleport its medic into a blocked spawn position')
    hooks.PlayerDeath.BGN_SpawnDanger(killer)
    bgNPC:SpawnVehicleWithActor(medic,true)
    assert(spawned==1, 'the ambulance spawn must become available after the killer dies')
''')

medics.execute('''
    local m=bgNPC.Medics
    local shooter={valid=true,GetPos=function() return Vector(20000,20000,0) end}
    local function hit(npc,kind,dmg)
        hooks.EntityTakeDamage.BGN_Medics_LastDamage(npc,{GetDamageType=function() return kind end,GetDamage=function() return dmg end,
            GetAttacker=function() return shooter end})
    end
    local function die(kind,dmg)
        local npc=Person(Vector(9000,9000,0)); npc.IsNPC=function() return true end
        npc.IsNextBot=function() return false end; npc.GetMaxHealth=function() return 100 end
        hit(npc,kind,dmg)
        hooks.BGN_OnKilledActor.BGN_Medics_Call(Actor(npc,'citizen'),killer)
        return m.calls[#m.calls]
    end
    setcv('bgn_medic_hopeless_chance',0)
    assert(not die(DMG_BULLET,30).hopeless, 'an ordinary death can be saved')
    assert(die(DMG_BLAST,30).hopeless, 'explosions cannot be saved')
    assert(not die(DMG_VEHICLE,30).hopeless and not die(DMG_CRUSH,30).hopeless, 'vehicle deaths use the ordinary save chance')
    assert(not die(DMG_BULLET,250).hopeless, 'distant shots use the ordinary save chance even on overkill')
    shooter.GetPos=function() return Vector(9000,9000,0) end
    assert(die(DMG_BULLET,30).hopeless and die(DMG_BUCKSHOT,30).hopeless, 'point-blank shots cannot be saved')
    shooter.GetPos=function() return Vector(20000,20000,0) end
    setcv('bgn_medic_hopeless_chance',100)
    assert(die(DMG_BULLET,30).hopeless, 'the chance makes any death hopeless')
    local call=m.calls[#m.calls]
    assert(not m.IsHandling(call.pos), 'no medic assigned yet: the police may take the body')
    call.medic=Actor(Person())
    assert(m.IsHandling(call.pos), 'a medic on the way keeps the police off the body')
    call.verdict=true
    assert(not m.IsHandling(call.pos), 'after the verdict the police take it')
''')

gesture = realm(True)
gesture.execute('''
    bgNPC.Actor={Helpers={}}; bgNPC.Assert={Arg=function() end,NonEmptyString=function() end}
    function isbool(v) return type(v)=='boolean' end
    bgNPC.Table.Random=function(t) return t[1] end
    bgNPC.States={Register=function(n,_,v) bgNPC.States[n]=v end,
        HasAction=function(n,f) return bgNPC.States[n] and bgNPC.States[n][f]~=nil end,
        Call=function(n,f,actor,...) local s=bgNPC.States[n]; if s and s[f] then return s[f](actor,...) end end}
    playing=false
    bgNPC.Animator={Play=function() playing=true; return {time=5} end,Stop=function() playing=false end}
''')
load(gesture, 'actor/components/sh_state.lua', 'brain/fsm/states/sv_random_gesture.lua')
gesture.execute('''
    actor=setmetatable({mechanics={states_controller=true},data={},state_delay=0,
        state_data={state='walk',data={}},IsAlive=function() return true end,
        GetNPC=function() return {} end,StopWalk=function() end,
        ResetSequence=function() bgNPC.Animator.Stop() end}, {__index=bgNPC.Actor})
    setcv('bgn_module_custom_gestures',1)
    actor:SetState('random_gesture')
    assert(playing and actor:GetState()=='random_gesture', 'state entry must not cancel the gesture it just started')
    now=106
    bgNPC.States.random_gesture.update(actor,'random_gesture',actor:GetStateData())
    assert(not playing and actor:GetState()=='walk')
    setcv('bgn_module_custom_gestures',0)
    actor:SetState('random_gesture')
    assert(not playing and actor:GetState()=='walk')
    actor.is_animated=false
    actor.IsAnimationPlayed=function() return true end
    actor.IsSequenceFinished=function() return true end
    actor.GetNPC=function() return {} end
    actor.ResetSequence=function() error('static controller must not stop a custom gesture') end
    bgNPC.Actors.GetAll=function() return {actor} end
''')
load(gesture, 'systems/sv_static_animation_controller.lua')
gesture.execute('hooks.Think.BGN_ActorAnimationController()')
gesture.execute('''
    actor.is_animated=true
    actor.IsLoopSequence=function() return false end
    actor.PlayNextStaticSequence=function() return false end
    actor.ResetSequence=function(self) self.reset=true end
    hooks.Think.BGN_ActorAnimationController()
    assert(actor.reset, 'ordinary static sequences must still finish normally')
''')

animation_client = realm(False)
animation_client.execute('''
    RENDERGROUP_OPAQUE=1; EF_BONEMERGE=1; EF_BONEMERGE_FASTCULL=2
    function Model(v) return v end
    function Prop()
        return {valid=true,GetPos=function() return Vector() end,GetAngles=function() return {} end,
            GetModel=function() return 'model' end,GetSkin=function() return 0 end,GetBodyGroups=function() return {} end,
            LookupBone=function() return 1 end,SetPos=function() end,SetAngles=function() end,
            GetColor=function() return {} end,GetMaterial=function() return '' end,GetModelScale=function() return 1 end,
            GetMaterials=function() return {} end,SetColor=function() end,SetMaterial=function() end,SetModelScale=function() end,
            SetParent=function() end,AddEffects=function() end,SetSkin=function() end,
            SetNoDraw=function(self,v) self.hidden=v end,Remove=function(self) self.valid=false end}
    end
    ClientsideModel=function() return Prop() end
    original=function() end
    npc=Prop(); npc.RenderOverride=original
    weapon=Prop(); npc.GetActiveWeapon=function() return weapon end
    animator=Prop()
''')
load(animation_client, 'core/sh_animator.lua')
animation_client.execute('''
    local a=bgNPC.Animator
    local start=received['bgn.anim_start'].f
    start(nil,npc,animator,'dance',1,105)
    assert(a.IsPlaying(npc) and npc.RenderOverride~=original and weapon.hidden)
    a.Get(npc).model.valid=false
    hooks.Think.BGN_Animator()
    assert(not a.IsPlaying(npc) and npc.RenderOverride==original and not weapon.hidden,
        'a vanished client model must never leave an invisible actor')
    start(nil,npc,animator,'dance',1,105)
    now=105; hooks.Think.BGN_Animator()
    assert(not a.IsPlaying(npc) and npc.RenderOverride==original and not weapon.hidden,
        'the deadline must restore rendering even if the stop message is missed')
    start(nil,npc,animator,'dance',1,104)
    assert(not a.IsPlaying(npc), 'a delayed expired start must not hide a walking actor')
    start(nil,npc,animator,'dance',1,0)
    now=1000; hooks.Think.BGN_Animator()
    assert(a.IsPlaying(npc), 'looping animations have no automatic deadline')
    received['bgn.anim_stop'].f(nil,npc)
    assert(not a.IsPlaying(npc) and npc.RenderOverride==original)
''')

police_weapons = realm(True)
police_weapons.execute('bgNPC.Modes.IsAggressive=function() return false end')
police_weapons.execute('''
    bgNPC.Assert={Arg=function() end}
    bgNPC.Util.GetCVar=function(name) return GetConVar(name) end
    bgNPC.cfg.melee_weapons={'weapon_stunstick','weapon_crowbar','none'}
    bgNPC.Table.HasValue=function(t,v) for _,x in ipairs(t) do if x==v then return true end end return false end
    table.HasValue=bgNPC.Table.HasValue
    list.GetForEdit=function() return {} end
    local protected=false
    list.Set('BGN_Modules','player_arrest',{IsProtected=function() return protected end})
    function protect(value) protected=value end
    function Weapon(class)
        return {valid=true,GetClass=function() return class end}
    end
    enemy={valid=true,pos=Vector(200,0,0),GetPos=function(self) return self.pos end,
        GetActiveWeapon=function(self) return self.weapon end,
        IsPlayer=function() return true end, IsNPC=function() return false end, IsNextBot=function() return false end,
        IsVehicle=function() return false end,InVehicle=function(self) return self.in_vehicle or false end}
    npc={valid=true,pos=Vector(),weapons={},GetPos=function(self) return self.pos end,
        GetActiveWeapon=function(self) return self.active end,
        GetWeapon=function(self,class) return self.weapons[class] end,
        Give=function(self,class) self.weapons[class]=Weapon(class); return self.weapons[class] end,
        SelectWeapon=function(self,class) self.active=self.weapons[class] end,
        GetClass=function() return 'npc_metropolice' end}
    actor={class='npc_metropolice',state_data={},IsAlive=function() return true end,IsNPC=function() return true end,
        GetType=function() return 'police' end,GetNPC=function() return npc end,
        HasTeam=function(_,team) return team=='police' end,GetNearEnemy=function() return enemy end,GetEnemy=function() return enemy end,
        GetActorWeapon=function() return 'weapon_pistol' end,
        GetStateData=function(self) return self.state_data end,
        GetBody=function() return {RemoveActiveWeapon=function() npc.active=nil end} end}
    function new_fight()
        actor.state_data={}
        npc.active=Weapon('weapon_stunstick')
    end
    function expect(class)
        bgNPC.Combat.EquipActor(actor)
        assert((npc.active and npc.active:GetClass())==class, 'unexpected police weapon: '..tostring(class))
    end
    setcv('bgn_disable_weapon_police',0)
    setcv('bgn_arrest_safe_weapons','weapon_fists, gmod_tool,weapon_physgun')
''')
police_weapons.execute("list.Set('', 'wanted', {HasWanted=function() return wanted_target==true end})")
load(police_weapons, 'api/sv_combat.lua', 'api/sv_police_force.lua')
police_weapons.execute('''
    npc.active=Weapon('weapon_stunstick')
    expect('weapon_stunstick') -- no attack, no kills
    enemy.bgn_last_attack=now
    expect('weapon_stunstick') -- an unarmed first offender
    enemy.bgn_has_killed=true
    expect('weapon_pistol') -- must switch away from an already equipped stick
    enemy.pos=Vector(75,0,0)
    expect('weapon_pistol') -- closing in must not downgrade a fight to melee
    enemy.bgn_last_attack=now-30
    expect('weapon_pistol') -- a pause in attacks must not downgrade the same fight either
    new_fight(); expect('weapon_pistol') -- a new state does not erase the kill
    enemy.bgn_has_killed=nil
    enemy.weapon=Weapon('weapon_smg1'); expect('weapon_stunstick') -- a firearm alone does not forbid the baton
    wanted_target=true; expect('weapon_pistol')
    protect(true); expect('weapon_pistol') -- surrender keeps the firearm without granting permission to fire
    protect(false); wanted_target=false; expect('weapon_stunstick')
    actor.police_harm={[enemy]={count=5,critical=false}}; expect('weapon_stunstick')
    actor.police_harm[enemy].count=6; expect('weapon_pistol')
    actor.police_harm[enemy]={count=1,critical=true}; expect('weapon_pistol')
    actor.police_harm=nil; expect('weapon_stunstick') -- reset releases the choice, even in the same state
    actor.class='npc_combine_s'; enemy.bgn_last_attack=nil
    npc.active=nil; expect('weapon_pistol') -- other law enforcement keeps its existing rules
    npc.active=Weapon('weapon_shotgun'); expect('weapon_shotgun')
    actor.class='npc_metropolice'; enemy.weapon=nil; enemy.bgn_last_attack=now
    hooks.OnNPCKilled.BGN_PoliceLethalThreat({},enemy)
    assert(enemy.bgn_has_killed)
    expect('weapon_pistol') -- wanted statistics can have been reset after the first kill
    hooks.PlayerDeath.BGN_PoliceLethalThreat(enemy,nil,enemy)
    assert(not enemy.bgn_has_killed and not enemy.bgn_last_attack)
    new_fight()
    expect('weapon_stunstick')
    enemy.in_vehicle=true; expect('weapon_pistol') -- a baton cannot reach a driver: shoot at the car
    enemy.in_vehicle=nil
''')
# The damage hook precedes the GMod-only continue statements in the surrender timer.
police_weapons.execute((ROOT / 'systems/arrest/sv_surrender.lua').read_text(encoding='utf-8-sig')
                       .split("timer.Create('BGN_Surrender'", 1)[0])
police_weapons.execute('''
    local victim={IsPlayer=function() return false end,IsNPC=function() return true end}
    local damage={GetAttacker=function() return enemy end,GetDamage=function() return 5 end,GetInflictor=function() end}
    local record=hooks.EntityTakeDamage.BGN_Surrender_LastAttack
    record(victim,damage); assert(enemy.bgn_last_attack==now)
    enemy.bgn_last_attack=nil; damage.GetDamage=function() return 0 end
    record(victim,damage); assert(enemy.bgn_last_attack==nil)
    damage.GetDamage=function() return 5 end
    record(enemy,damage); assert(enemy.bgn_last_attack==nil)
    enemy.IsPlayer=function() return false end; enemy.IsNextBot=function() return true end
    record(victim,damage); assert(enemy.bgn_last_attack==now, 'NextBot attacks must count too')
    enemy.bgn_last_attack=nil
    hooks.EntityFireBullets.BGN_PoliceLastAttack(enemy)
    assert(enemy.bgn_last_attack==now, 'a missed shot must still count as an attack')
    enemy.GetActiveWeapon=nil
    assert(not bgNPC.Combat.CanPoliceShoot(enemy), 'unarmed third-party NextBots may have no weapon API')
''')

gangs = realm(True)
load(gangs, 'systems/npcs/sv_gang_models.lua')
gangs.execute('''
    function IsValid(v) return v ~= nil end
    local function body(model)
        local n={model=model,subs={}}
        function n:GetModel() return self.model end
        function n:SetModel(m) self.model=m end
        function n:SetKeyValue(k,v) self[k]=v end
        function n:GetMaterials() return {'models/humans/x/face','models/humans/x/citizen_sheet'} end
        function n:SetSubMaterial(i,m) self.subs[i]=m end
        return n
    end
    local data={gang='crows',heavy_chance=100}
    local npc=body('models/humans/group01/male_01.mdl')
    hooks.BGN_PreSpawnActor.BGN_Gangs_Model(npc,'gangster_crows',data)
    assert(npc.model:find('group03') and npc.citizentype==4, 'a heavy member wears rebel gear')
    data.heavy_chance=0
    hooks.BGN_PreSpawnActor.BGN_Gangs_Model(npc,'gangster_crows',data)
    assert(npc.model:find('group01'), 'a light member wears citizen clothes')
    hooks.BGN_PreSpawnActor.BGN_Gangs_Model(npc,"gangster",{})
    assert(hooks.BGN_PreSetActorModel.BGN_Gangs_KeepModel(nil,nil,nil,{gang="crows"})==true and hooks.BGN_PreSetActorModel.BGN_Gangs_KeepModel(nil,nil,nil,{})==nil)
    local actor={weapon='weapon_shotgun',GetData=function() return {gang='wolves',heavy_weapons={'weapon_smg1'},light_weapons={'weapon_pistol'}} end,
        GetNPC=function() return npc end}
    npc.model='models/humans/group03/female_02.mdl'
    hooks.BGN_InitActor.BGN_Gangs_Weapon(actor)
    assert(actor.weapon=='weapon_smg1' and npc.subs[1]=='background_npcs/gangs/wolves/heavy_female', 'class from the model')
    npc.model='models/humans/group01/male_03.mdl'
    hooks.BGN_ActorEntityChanged.BGN_Gangs_Dress(actor,nil,npc)
    assert(npc.subs[1]=='background_npcs/gangs/wolves/light_male', 'redressed after the body changes')
''')

sharing = realm(True)
load(sharing, 'core/sh_util.lua')
sharing.execute('''
    all={}; peaceful=false
    bgNPC.Modes={IsPeaceful=function() return peaceful end}
    bgNPC.Combat={IsFighting=function() return false end,IsUnarmedPedestrian=function() return false end}
    bgNPC.Vision={HasLineOfSight=function(watcher,source) return not watcher.hidden and not source.hidden end}
    bgNPC.Actors={GetAll=function() return all end,GetInRadius=function(pos,radius)
        local near={}
        for _,a in ipairs(all) do if a:GetNPC():GetPos():DistToSqr(pos)<=radius^2 then near[#near+1]=a end end
        return near
    end}
    function Member(gang,x)
        local npc={valid=true,pos=Vector(x,0,0),GetPos=function(self) return self.pos end}
        local a={data={gang=gang},npc=npc,enemies={},enemies_count=0,state='walk',alive=true}
        function a:GetNPC() return npc end
        function a:IsAlive() return self.alive end
        function a:InVehicle() return self.seated end
        function a:HasNoEnemies() return self.enemies_count==0 end
        function a:IsWanted() return self.wanted end
        function a:IsCivilian() return not self.police and not self.data.gang end
        function a:HasState(state) return self.state==state end
        function a:HasEnemy(e) for _,v in ipairs(self.enemies) do if v==e then return true end end return false end
        function a:HasTeam(other)
            if type(other)=='string' then return other=='police' and self.police end
            return other.enemies~=nil and self.data.gang==other.data.gang
        end
        function a:AddEnemy(e)
            if self.refuse or self:HasEnemy(e) then return end
            self.enemies[#self.enemies+1]=e; self.enemies_count=#self.enemies
        end
        function a:EqualStateGroup() return self.state=='walk' end
        function a:GetReactionForProtect() self.asked=true; return 'ignore' end
        function a:ShareEnemyMemory() return false end
        function a:RemoveAllTargets() self.targets_cleared=true end
        function a:SetState(state) self.state=state end
        all[#all+1]=a; return a
    end
    setcv('bgn_enemy_share_period',2); setcv('bgn_gang_help_chance',0)
    function IsValid(v) return v~=nil and v.valid==true end
''')
load(sharing, 'systems/sv_fight_roster.lua')
load(sharing, 'systems/sv_enemy_sharing.lua')
sharing.execute('''
    local enemy={valid=true,data={},IsPlayer=function() return false end,Health=function() return 100 end}
    local source=Member('crows',0); source:AddEnemy(enemy)
    local known=Member('crows',5); known:AddEnemy(enemy)
    local wanted=Member('crows',6); wanted.wanted=true
    local crowd={}
    for i=1,12 do crowd[i]=Member('crows',i*500) end
    local hidden=Member('crows',10); hidden.npc.hidden=true
    local rival=Member('wolves',20)
    local dead=Member('crows',30); dead.alive=false
    local protected=Member('crows',40); protected.refuse=true
    local seated=Member('crows',50); seated.seated=true
    local busy=Member('crows',60); busy.state='defense'
    timers.BGN_EnemySharing()
    for _,a in ipairs(crowd) do
        assert(a:HasEnemy(enemy) and a.state=='defense' and a.targets_cleared and not a.asked,
            'all visible gang allies join, even beyond 1000, without a chance roll or a protection cooldown')
    end
    assert(known.state=='defense', 'an ally that already knows the enemy still joins the fight')
    assert(wanted:HasEnemy(enemy) and wanted.state=='retreat', 'wanted allies keep their retreat behavior')
    assert(not hidden:HasEnemy(enemy) and not rival:HasEnemy(enemy) and not dead:HasEnemy(enemy))
    assert(not protected:HasEnemy(enemy) and protected.state=='walk', 'a refused enemy must not start combat')
    assert(seated:HasEnemy(enemy) and busy:HasEnemy(enemy), 'seated and busy allies receive the threat too')
    hidden.npc.hidden=false; now=now+2; timers.BGN_EnemySharing()
    assert(hidden:HasEnemy(enemy) and hidden.state=='defense', 'a late arrival joins when an ally becomes visible')
    local late=Member('crows',0)
    timers.BGN_EnemySharing(); assert(not late:HasEnemy(enemy), 'respect the sharing interval')
    now=now+2; peaceful=true; timers.BGN_EnemySharing(); assert(not late:HasEnemy(enemy))
    peaceful=false; setcv('bgn_enemy_share_period',0); timers.BGN_EnemySharing(); assert(not late:HasEnemy(enemy))
    setcv('bgn_enemy_share_period',2); enemy.valid=false; timers.BGN_EnemySharing(); assert(not late:HasEnemy(enemy))
    enemy.valid=true; source.seated=true; now=now+2; timers.BGN_EnemySharing(); assert(late:HasEnemy(enemy))
    all={}; bgNPC.enemy_share_next=nil
    local officer=Member(nil,0); officer.police=true; officer:AddEnemy(enemy)
    local near=Member(nil,10); local far=Member(nil,1500)
    timers.BGN_EnemySharing()
    assert(near:HasEnemy(enemy) and near.asked and near.state=='ignore', 'ordinary allies keep their configured reaction')
    assert(not far:HasEnemy(enemy), 'ordinary enemy sharing keeps its radius')
''')

cooldown = realm(True)
cooldown.execute('''
    table.Empty=function(t) for k in pairs(t) do t[k]=nil end end
    function IsValid(v) return v ~= nil and v.valid ~= false end
    setcv('bgn_fight_cooldown',0)
    function Who(x) local n={pos=Vector(x,0,0),GetPos=function(self) return self.pos end}; return {GetNPC=function() return n end,HasTeam=function() return false end} end
    bgNPC.Actors={Get=function(e) if not e.foreign then return e end end}
    function Foe(player) return {valid=true,IsPlayer=function() return player end} end
''')
load(cooldown, 'systems/sv_fight_cooldown.lua')
cooldown.execute('''
    local C=bgNPC.FightCooldown
    local a,b,far=Foe(false),Foe(false),Foe(false)
    assert(C.Allow(Who(0),a) and C.Allow(Who(0),b), 'off by default: nobody is blocked')
    setcv('bgn_fight_cooldown',30)
    assert(C.Allow(Who(0),a), 'the first skirmish opens the window')
    assert(C.Allow(Who(100),a), 'joining the same skirmish is allowed')
    assert(not C.Allow(Who(100),b), 'a new attacker nearby is blocked')
    assert(C.Allow(Who(100),Foe(true)), 'a player attacker is never blocked')
    local foreign=Foe(false); foreign.foreign=true
    assert(C.Allow(Who(100),foreign), 'an NPC or NextBot of another mod is never blocked')
    assert(C.Allow(Who(9000),far), 'far away is a separate skirmish')
    now=now+31
    assert(C.Allow(Who(100),b), 'after the window the new event passes')
''')

pack = realm(True)
pack.execute('''
    all={}
    function Member(idx,gang,state)
        local npc={valid=true,idx=idx,pos=Vector(idx*10,0,0),EntIndex=function(self) return self.idx end,GetPos=function(self) return self.pos end}
        local a={data={gang=gang},GetNPC=function() return npc end,GetPos=function() return npc.pos end,
            GetStateData=function() return {schedule='run'} end,IsAlive=function() return true end,GetState=function() return state end}
        all[#all+1]=a
        return a
    end
    bgNPC.Actors={GetAll=function() return all end}
    function IsValid(v) return v ~= nil and v.valid ~= false end
''')
load(pack, 'systems/npcs/sv_gang_pack.lua')
pack.execute('''
    local P=bgNPC.GangPack
    local lead,f1,f2=Member(5,'crows','walk'),Member(7,'crows','walk'),Member(9,'crows','walk')
    local other=Member(2,'wolves','walk')
    local idle=Member(17,'crows','idle')
    local dead=Member(1,'crows','walk'); dead.IsAlive=function() return false end
    local dest=Vector(1000,0,0)
    local d,delay=P.Destination(lead,dest); assert(d==dest and delay==nil and not lead.pack_leader, 'the leader picks its own way')
    local schedule
    d,delay,schedule=P.Destination(f1,Vector(-500,0,0)); assert(delay and math.abs(d.x-lead:GetPos().x)<=180 and math.abs(d.y)<=180 and schedule=='run', 'a follower stays near its leader and uses its pace')
    P.Destination(f2,dest); assert(f2.pack_leader==lead, 'three members share one pack')
    local extra,next1,next2=Member(11,'crows','walk'),Member(13,'crows','walk'),Member(15,'crows','walk')
    P.Destination(next2,dest); P.Destination(next1,dest); P.Destination(extra,dest)
    assert(not extra.pack_leader and next1.pack_leader==extra and next2.pack_leader==extra, 'six members form two packs of three regardless of update order')
    local follower=Member(19,'crows','walk')
    P.Destination(follower,dest)
    assert(follower.pack_leader==idle, 'a living member outside walk can lead a pack; dead members cannot')
    extra:GetNPC().pos=Vector(9000,0,0)
    P.Destination(next1,dest); assert(not next1.pack_leader, 'a distant leader is replaced')
    local keep=f1.pack_offset; P.Destination(f1,Vector(0,0,0)); assert(f1.pack_offset==keep, 'the offset stays while the leader stays the same')
    d,delay=P.Destination(other,Vector(3,0,0)); assert(delay==nil and d.x==3, 'another gang is its own pack')
    d,delay=P.Destination({data={},GetNPC=lead.GetNPC},Vector(4,0,0)); assert(d.x==4 and delay==nil, 'actors outside gangs are not touched')
''')

# Parse every changed/new Lua module with the same LuaJIT language version as GMod.
paths = ['actor/sh_actor.lua', 'api/sh_actors.lua', 'api/sh_statistics.lua',
         'modules/sv_followers_mod.lua', '../entities/npc_decentvehicle_passenger/init.lua',
         'core/sh_cvars.lua', 'systems/wanted/sh_wanted_class.lua', 'systems/wanted/sv_wanted_actions.lua',
         'core/sh_animator.lua', 'cvars/sh_cvars.lua', 'systems/sv_medics.lua',
         'systems/sv_static_animation_controller.lua', 'brain/fsm/states/sv_random_gesture.lua',
         'brain/fsm/states/sv_medic_revive.lua', 'ui/menu/cl_menu_pages.lua',
         'actor/sync/cl_sync.lua', 'actor/sync/sv_sync.lua', 'actor/cl_actor_voice.lua', 'actor/events/sv_self_damage.lua',
         'systems/wanted/cl_wanted_sync.lua', 'systems/arrest/sv_arrest.lua', 'nav/sh_node_graph.lua', 'nav/sv_nav.lua',
         'nav/legacy/sh_legacy_nodes.lua', 'nav/io/sh_route_dupe.lua', 'nav/generator/sv_generator.lua',
         'nav/providers/sv_custom_provider.lua', 'nav/io/sh_nav_editor.lua',
         'nav/io/sh_compile.lua', 'actor/events/sv_save_restore.lua',
         'modules/dv/sh_dv_vehicle.lua', 'actor/components/sh_vehicle.lua',
         'modules/dv/sv_car_damage_reaction.lua', '../entities/bgn_fakeplayer/shared.lua',
         '../entities/npc_decentvehicle_passenger/shared.lua',
         'ui/settings/cl_classic_settings.lua', 'actor/components/sh_movement.lua',
         'actor/body/sv_npc_body.lua', 'modules/dv/sv_pedestrian_traffic.lua', 'modules/dv/sv_vehicle_traffic.lua', '../entities/npc_dvbgn_police.lua']
for path in paths:
    client.execute('assert(loadstring(...))', luajit_source(path))
assert (ROOT / 'ui/settings/cl_classic_settings.lua').read_text(encoding='utf-8-sig').count('OpenNewMenuButton(panel)') == 2
spawns = realm(True)
spawns.execute('''
    bgNPC.Assert={True=function(value,message) assert(value,message) end}
    local angles={}
    angles.__index=angles
    function Angle(p,y,r) return setmetatable({p=p or 0,y=y or 0,r=r or 0},angles) end
    function angles.__add(a,b) return Angle(a.p+b.p,a.y+b.y,a.r+b.r) end
    function angles.__sub(a,b) return Angle(a.p-b.p,a.y-b.y,a.r-b.r) end
    local vec=getmetatable(Vector())
    function vec.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
    function vec:Angle() return Angle(0,math.deg(math.atan2(self.y,self.x)),0) end
    local function wheels(x,y)
        return {CustomWheels=true,CustomWheelPosFL=Vector(x,y+10),CustomWheelPosFR=Vector(x,y-10),
            CustomWheelPosRL=Vector(-x,-y+10),CustomWheelPosRR=Vector(-x,-y-10)}
    end
    local definitions={standard={SpawnAngleOffset=90,Members=wheels(1,0)},sideways={Members=wheels(0,-1)},reversed={Members=wheels(-1,0)}}
    bgNPC.Util.EntityTimer=function() end
    list={GetForEdit=function(name) return name=='simfphys_vehicles' and definitions or {native={Class='prop_vehicle_jeep',Model='car.mdl'}} end}
    simfphys={SpawnVehicleSimple=function(class,pos,ang) return {valid=true,class=class,pos=pos,ang=ang} end}
    ents={Create=function()
        return {valid=true,SetModel=function() end,SetPos=function() end,SetAngles=function() end,
            Spawn=function() end,Activate=function() end}
    end}
''')
spawn_source = (ROOT / 'spawner/sv_dv_spawner.lua').read_text(encoding='utf-8-sig')
spawns.execute(spawn_source.split('local function GetNearPoints', 1)[0] + 'function bgNPC:SpawnVehicle(' + spawn_source.split('function bgNPC:SpawnVehicle(', 1)[1].split('function bgNPC:SpawnVehicleWithActor', 1)[0])
spawns.execute('''
    for _, heading in ipairs({0,45,180,-90}) do
        for class, local_forward in pairs({standard=0,sideways=-90,reversed=180}) do
            local vehicle=bgNPC:SpawnVehicle(class,Vector(10,20,50),Angle(0,heading,0))
            assert(vehicle.ang.y+local_forward==heading, 'physical front must face along the road')
            assert(vehicle.pos==Vector(10,20,50))
            assert(vehicle.isBgnVehicle, 'spawned cars must be marked independently of their AI')
        end
    end
    local vehicle=bgNPC:SpawnVehicle('sideways',Vector(10,20,50),Angle(0,45,0),Vector(0,0,5),Angle(0,10,0))
    assert(vehicle.ang.y==145 and vehicle.pos==Vector(10,20,55), 'actor offsets must also reach simfphys')
    assert(bgNPC:SpawnVehicle('native').isBgnVehicle, 'Source vehicles must be marked too')
''')
cleanup = realm(True)
load(cleanup, 'spawner/sh_spawn_view.lua')
cleanup.execute('''
    setcv('bgn_enable',1); setcv('bgn_enable_dv_support',1)
    setcv('bgn_spawn_radius',3000); setcv('bgn_vehicle_cleanup_time',120)
    bgNPC.Vision={PlayerCanSeePos=function(_,p) return visible and p.x==100 end}
    local eye={valid=true,EyePos=function() return Vector(500,500,64) end}
    function NewPlayer()
        return {valid=true,GetPos=function() return Vector() end,GetVehicle=function(self) return self.seat end,
            GetViewEntity=function() return eye end,InVehicle=function() return false end}
    end
    viewers={NewPlayer()}
    player.GetAll=function() return viewers end; player.GetCount=function() return #viewers end
    util.TraceLine=function(t)
        assert(t.start==eye:EyePos(), 'trace from the active camera')
        return {Hit=not (edge_clear and t.endpos.x==100),Entity=trace_entity}
    end
    function NewCleanupCar(marked)
        now=0; visible=false; edge_clear=false; trace_entity=nil
        viewers={NewPlayer()}; setcv('bgn_vehicle_cleanup_time',120)
        local car={valid=true,isBgnVehicle=marked,pos=Vector()}
        function car:GetPos() return self.pos end
        function car:OBBMins() return Vector(-100,-40,0) end
        function car:OBBMaxs() return Vector(100,40,60) end
        function car:OBBCenter() return Vector(0,0,30) end
        function car:LocalToWorld(p) return self.pos+p end
        function car:NearestPoint() return self:LocalToWorld(Vector(100,40,60)) end
        function car:GetParent() end
        local provider={car=car,driver=true}
        function provider:GetVehicle() return car end
        function provider:GetDriver() return self.driver end
        function provider:GetPassengers() return {} end
        function provider:RemoveActors() end
        function provider:GetVehicleAI() return nil end
        function provider:IsValidAI() return false end
        function provider:Remove() car.valid=false end
        bgNPC.DVCars={provider}
        return provider,car
    end
''')
load(cleanup, 'spawner/sv_dv_remover.lua')
cleanup.execute('''
    local tick=timers.BGN_Timer_DVCars_Remover
    local p,c=NewCleanupCar(true); tick()
    now=119; tick(); assert(c.valid, 'allow the full grace period')
    now=120; tick(); assert(not c.valid and #bgNPC.DVCars==0, 'remove a hidden stuck car even near a player')
    p,c=NewCleanupCar(true); tick(); c.pos=Vector(60,0,0); now=60; tick()
    c.pos=Vector(-60,0,0); now=120; tick(); assert(not c.valid, 'rocking is not progress')
    p,c=NewCleanupCar(true); tick(); c.pos=Vector(129,0,0); now=60; tick()
    now=179; tick(); assert(c.valid, 'real progress resets the stuck timer')
    now=180; tick(); assert(not c.valid)
    p,c=NewCleanupCar(true); p.driver=nil; tick()
    c.pos=Vector(200,0,0); now=60; tick(); c.pos=Vector(400,0,0); now=120; tick()
    assert(not c.valid, 'a rolling driverless car must still expire')
    p,c=NewCleanupCar(true); p.driver=nil; tick(); p.driver=true
    c.pos=Vector(200,0,0); now=60; tick(); c.pos=Vector(400,0,0); now=120; tick()
    assert(c.valid, 'a returning driver resets the empty timer')
    p,c=NewCleanupCar(true); tick(); edge_clear=true; now=120; tick()
    assert(c.valid, 'a clear ray to an edge protects a car even outside the field of view')
    edge_clear=false; visible=true; tick(); assert(c.valid, 'FOV protection does not require a clear ray')
    visible=false; viewers[2]=NewPlayer(); viewers[2].seat=c; tick()
    assert(c.valid, 'any player inside the car prevents cleanup')
    viewers[2].seat=nil; trace_entity={valid=true,GetParent=function() return c end}; tick()
    assert(c.valid, 'hitting a child of the car counts as seeing it')
    trace_entity=nil; tick(); assert(not c.valid)
    p,c=NewCleanupCar(false); tick(); now=1000; tick(); assert(c.valid, 'foreign cars are not force-cleaned')
    p,c=NewCleanupCar(true); setcv('bgn_vehicle_cleanup_time',0); tick(); now=1000; tick(); assert(c.valid)
''')
access = realm(True)
access.execute('''
    bgNPC.Assert={Arg=function() end}; bgNPC.Util.NextId=function() return 1 end
    bgNPC.Table.HasValue=function() return false end; DecentVehicleDestination={}
    FindMetaTable=function() return {} end
    string.Explode=function(sep,s)
        local result={}; local start=1
        while true do local at=s:find(sep,start,true); if not at then result[#result+1]=s:sub(start); return result end
            result[#result+1]=s:sub(start,at-1); start=at+#sep end
    end
''')
load(access, 'modules/dv/sh_dv_vehicle.lua')
access.execute('''
    local a={vehicle_speed={calm=250},GetStateGroupName=function() return 'calm' end}
    local dv={Waypoint={SpeedLimit=400},GetCurrentMaxSpeed=function() return 200 end,
        bgnProvider={GetDriver=function() return a end}}
    BGN_VEHICLE:OverrideVehicle(dv)
    assert(dv:GetCurrentMaxSpeed()==125, 'speed override retains the original DV corner slowdown')
    a.vehicle_speed=nil; a.vehicle_multiply_speed={calm=2}
    assert(dv:GetCurrentMaxSpeed()==400, 'state multiplier retains DV slowdown')
    a.vehicle_multiply_speed=nil
    assert(dv:GetCurrentMaxSpeed()==200, 'ordinary traffic uses the original DV speed')
    local car={valid=true,GetDriver=function() end,CallOnRemove=function() end,GetMaxHealth=function() return 0 end}
    local police={HasTeam=function(_,team) return team=='police' end,IsAlive=function() return true end}
    local citizen={HasTeam=function() return false end,GetVehicleGroup=function() return 'residents' end}
    local p=BGN_VEHICLE:Instance(car,'police','police')
    assert(car.bgnPoliceVehicle and p:CanUse(police) and not p:CanUse(citizen))
    citizen.last_vehicle=p
    assert(not p:CanBoard(citizen) and not p:CanSeize(citizen), 'last vehicle and seizure cannot bypass police access')
    assert(p:SetDriver(citizen)==false and p:AddPassenger(citizen)==false)
    assert(not p.driver and #p.passengers==0)
    p:SetGroup('residents'); assert(not p:CanUse(citizen), 'group changes cannot remove police designation')
    local ambulance=BGN_VEHICLE:Instance({valid=true,CallOnRemove=function() end},'medics|npc_dvbgn_police|ambulance|2','medic')
    assert(ambulance:CanUse(citizen), 'police AI class does not make an ambulance a police car')
    local seat={GetClass=function() return 'prop_vehicle_prisoner_pod' end,GetDriver=function() end}
    car.GetChildren=function() return {seat} end
    p.ai={valid=true}; p.driver=police; p.passengers={police}; p.passengers_limit=2
    local crew={last_vehicle=p,HasTeam=police.HasTeam}
    local speed=25
    function car:GetVelocity() return {LengthSqr=function() return speed^2 end} end
    assert(p:CanBoard(crew), 'returning crew may use a free passenger seat after their driver boards')
    speed=26
    assert(not p:CanBoard(crew), 'a departing driver must not attract a passenger on foot')
    speed=0
    car.GetMaxHealth=function() return 100 end; car.Health=function() return 20 end
    assert(not p:CanBoard(crew), 'police do not reboard a critically damaged car and immediately exit again')
    car.GetMaxHealth=function() return 0 end
    car.GetDriver=function() return p.ai end
    assert(p:CanBoard(crew), 'simfphys exposes the DV remote driver through GetDriver')
    car.GetDriver=function() return {valid=true} end
    assert(not p:CanBoard(crew), 'a player driver still blocks autonomous boarding')
    car.GetDriver=function() end
    p.passengers_limit=1; assert(not p:CanBoard(crew), 'full crew vehicles are not boardable')
''')
movement = realm(True)
movement.execute('''
    bgNPC.Actor={}; bgNPC.Assert={Arg=function() end}; SCHED_FORCED_GO=1; SCHED_FORCED_GO_RUN=2
''')
load(movement, 'actor/components/sh_movement.lua')
movement.execute('''
    local cleared=0
    local a=setmetatable({dvDetour={},dvAvoidActive=true,body={ClearSchedule=function() cleared=cleared+1 end}}, {__index=bgNPC.Actor})
    a:StopWalk()
    assert(cleared==1 and not a.dvDetour and not a.dvAvoidActive, 'stopping an idle detour must really stop it')
    bgNPC.Class=function() return {} end
    CAP_DUCK=0; CAP_MOVE_SHOOT=0; CAP_USE=0; CAP_TURN_HEAD=0; CAP_SQUAD=0; CAP_AIM_GUN=0
    CAP_AUTO_DOORS=0; CAP_OPEN_DOORS=0
''')
load(movement, 'actor/body/sv_npc_body.lua')
movement.execute('''
    local schedules=0
    local e={valid=true,schedule=0,IsCurrentSchedule=function(self,id) return self.schedule==id end,
        SetLastPosition=function() end,GetCurrentSchedule=function(self) return self.schedule end,
        GetNPCState=function() return 0 end,SetSchedule=function(self,id) self.schedule=id; schedules=schedules+1 end}
    local b=setmetatable({ent=e,actor={}}, {__index=bgNPC.NPCBody})
    b:MoveTo(Vector(100,0,0),true); b:MoveTo(Vector(100,0,0),true)
    assert(schedules==1, 'unchanged goals must not reset a running NPC schedule')
    e.schedule=0; b:MoveTo(Vector(100,0,0),true)
    assert(schedules==2, 'an interrupted schedule must be restarted')
    b:MoveTo(Vector(150,0,0),true); assert(schedules==3, 'new goals must reach the engine')
''')
vehicles.execute('''
    local p=NewCar(); local a=NewActor()
    a:EnterVehicle(p.car)
    a.mechanics.use_vehicle=false
    timers['bgn_actor_enter_vehicle_'..a.uid]()
    assert(not a:InVehicle(), 'a pending boarding request must respect mechanics disabled by knockdown')

    local officer=NewActor()
    function officer:WalkToTarget() end
    function p:CanBoard() return self.available end
    local function turn()
        officer:SetState('go_to_police_car')
        officer.state_data.timeout=now+20
        assert(officer:EnterVehicle(p.car,true))
        return timers['bgn_actor_enter_vehicle_'..officer.uid]
    end
    p.available=true
    local seat=turn()
    officer:SetState('arrest')
    seat()
    assert(not officer:InVehicle(), 'an interrupted turn must not seat an arresting officer')
    seat=turn()
    near_player.pos=officer:GetPos()
    officer.enemies={near_player}
    seat()
    assert(not officer:InVehicle(), 'a close threat cancels boarding even before the next brain update')
    officer.enemies={}
    seat=turn()
    p.available=false
    seat()
    assert(not officer:InVehicle(), 'recheck the passenger seat and vehicle speed after turning')
    p.available=true
    seat=turn()
    seat()
    assert(officer:InVehicle(), 'an uninterrupted turn still seats the officer')
''')

# Door decisions use the real planner and keep flee reactions out of ordinary attack planning.
doors = realm(True)
doors.execute('''
    function table.Count(t) local n=0; for _ in pairs(t) do n=n+1 end; return n end
    function SortedPairs(t)
        local keys={}; for k in pairs(t) do keys[#keys+1]=k end; table.sort(keys)
        local i=0; return function() i=i+1; local k=keys[i]; if k then return k,t[k] end end
    end
    function string.StartWith(s,p) return s:sub(1,#p)==p end
    bgNPC.States={Call=function() end}; bgNPC.PoliceKnows=function() return false end
    bgNPC.Siege={CanStart=function() end}
    list.Set('', 'wanted', {HasWanted=function() return false end})
''')
load(doors, 'core/sh_class.lua', 'core/sh_util.lua', 'nav/sh_astar.lua', 'brain/goap/sv_goap.lua',
     'brain/goap/sv_goap_actions.lua', 'systems/sv_door_hold.lua', 'brain/sv_brain.lua',
     'brain/fsm/sv_fsm_brain.lua', 'brain/goap/sv_goap_brain.lua', 'tests/sv_brain.lua')
doors.execute('''
    for _,name in ipairs({'goap.planner','goap.sets'}) do tests[name](function(ok,message) assert(ok,message) end) end
    local position=Vector()
    local npc={valid=true,Health=function() return 100 end,GetMaxHealth=function() return 100 end,GetPos=function() return position end}
    local weapon={valid=true,GetClass=function() return weapon_class end}
    weapon_class='weapon_pistol'
    local enemy={valid=true,IsPlayer=function() return false end,GetActiveWeapon=function() return weapon end,GetPos=function() return Vector(200,0,0) end,Health=function() return 100 end}
    local actor={data={at_damage={fear=1}},mechanics={states_controller=true},enemies={enemy},enemies_count=1,state='fear',
        GetNPC=function() return npc end,GetPos=function() return position end,GetNearEnemy=function() return enemy end,GetEnemy=function() return enemy end,
        GetHealth=function() return hp or 100 end,GetMaxHealth=function() return 100 end,
        InVehicle=function() return false end,HasTeam=function() return false end,HasEnemy=function() return false end,
        IsWanted=function() return false end,HasNoEnemies=function() return false end,
        GetState=function(self) return self.state end,HasState=function(self,state) return self.state==state end,
        GetStateData=function() return {} end,SetState=function(self,state) self.state=state end}
    local D=bgNPC.Doors
    assert(D.Desperate(actor,enemy), 'unarmed versus a real weapon is desperate')
    weapon_class='gmod_tool'
    assert(not D.Desperate(actor,enemy), 'a tool alone does not make a hopeless fight')
    actor.weapon='weapon_pistol'; weapon_class='weapon_pistol'
    assert(not D.Desperate(actor,enemy), 'healthy, equally armed actors do not shelter automatically')
    hp=34; assert(D.Desperate(actor,enemy), 'below 35 percent is desperate'); hp=100
    actor.enemies={enemy,enemy}; actor.enemies_count=2
    assert(D.Desperate(actor,enemy), 'two enemies against one actor is desperate')
    bgNPC.Actors.GetAll=function() return {{weapon='weapon_pistol',IsAlive=function() return true end,GetPos=function() return position end,GetNPC=function() return npc end}} end
    actor.HasTeam=function() return true end
    assert(not D.Desperate(actor,enemy), 'an armed teammate balances two enemies')
    actor.HasTeam=function() return false end; bgNPC.Actors.GetAll=function() return {} end
    actor.enemies={enemy}; actor.enemies_count=1; actor.weapon=nil
    local door={valid=true,Fire=function(self,input) self.last_input=input end}
    local spot={door=door}
    assert(D.Reserve(actor,spot) and not D.Reserve({},spot), 'only one holder may reserve a door')
    D.Release(actor); assert(door.last_input==nil, 'cancel before closing does not unlock an unrelated door')
    spot.locked=true; assert(D.Reserve(actor,spot)); D.Release(actor)
    assert(door.last_input=='Unlock' and not D.held[door], 'owned temporary lock is released')
    actor.HasTeam=function(_,team) return team=='police' end
    assert(D.Find(actor,enemy)==nil, 'police cannot seek a door to hold')
    actor.HasTeam=function() return false end
    D.Find=function() end
    local brain=bgNPC.GOAPBrain(actor)
    brain:Update()
    assert(actor.state=='fear' and not brain.fighting, 'fear without an available shelter must stay fear')
    D.Find=function() return {} end; brain.next_sense=0
    brain:Update()
    assert(actor.state=='hold_door' and brain.door_escape, 'fear can borrow GOAP for door shelter')
    actor.state='fear'; brain:Update()
    assert(actor.state=='fear' and not brain.fighting, 'leaving shelter resumes fear rather than selecting attack')
    actor.state='walk'; brain:Update()
    assert(actor.state=='walk' and not brain.fighting, 'an enemy alone still cannot start combat or holding')
''')
for path in ('systems/sv_door_hold.lua', 'brain/fsm/states/sv_hold_door.lua', 'brain/fsm/states/sh_knocked_down.lua'):
    doors.execute('assert(loadstring(...))', (ROOT / path).read_text(encoding='utf-8-sig'))
print('PASS: existing regressions, vehicle lifecycle, door decisions/planner/ownership, cleanup and LuaJIT syntax')

# Direct attackers must be remembered on their first hit during an existing fight.
damage = realm(True)
damage.execute("""
    function isbool(v) return type(v)=='boolean' end
    local npc={valid=true}; local attacker={valid=true,IsPlayer=function() return false end}
    local old_enemy={valid=true}
    local victim={enemies={old_enemy},HasTeam=function() return shared end,
        HasState=function() return false end,IsCivilian=function() return false end,
        GetReactionForDamage=function() return 'defense' end,
        SetReaction=function(self,r) self.reaction=r end,GetLastReaction=function(self) return self.reaction end,
        EqualStateGroup=function() return false end,
        AddEnemy=function(self,e) self.enemies[#self.enemies+1]=e end,
        RemoveEnemy=function() end}
    local shooter={GetNearEnemy=function() end,HasTeam=function() return false end,EnemiesCount=function() return 1 end,
        HasEnemy=function() return true end,RemoveEnemy=function() end}
    bgNPC.Actors.Get=function(e) if e==npc then return victim elseif e==attacker then return shooter end end
    damage_npc=npc; damage_attacker=attacker; damage_victim=victim
""")
load(damage, 'actor/events/sv_self_damage.lua')
damage.execute("""
    bgNPC.Combat.IsTrafficHit=function() return false end
    local hit={GetDamage=function() return 10 end}
    hook.Run('BGN_TakeDamageFromNPC',damage_attacker,damage_npc,hit)
    assert(#damage_victim.enemies==2 and damage_victim.enemies[2]==damage_attacker,
        'a new attacker is remembered on the first hit while another enemy exists')
    damage_victim.enemies={}; shared=true
    hook.Run('BGN_TakeDamageFromNPC',damage_attacker,damage_npc,hit)
    assert(#damage_victim.enemies==0, 'shared teams still prevent retaliation')
    shared=false
    hook.Add('BGN_PreReactionTakeDamage','cancel',function() return true end)
    hook.Run('BGN_TakeDamageFromNPC',damage_attacker,damage_npc,hit)
    assert(#damage_victim.enemies==0, 'reaction cancellation still prevents adding enemies')
""")
print('PASS: first-hit enemy registration, shared-team immunity and reaction cancellation')

# Exercise the same isolated hook chains as the server self-tests.
audit = realm(True)


def audit_source(path):
    if path.startswith('background_npcs_core/'):
        return luajit_source(path.removeprefix('background_npcs_core/'))
    return luajit_source('../' + path)


audit.globals().read_source = audit_source
audit.execute("""
    function CompileFile(path) return assert(loadstring(read_source(path), '@'..path)) end
    function isbool(v) return type(v)=='boolean' end
    function table.Empty(t) for k in pairs(t) do t[k]=nil end end
    function table.HasValue(t, item)
        for _, value in pairs(t) do if value==item then return true end end
        return false
    end
    function table.RemoveByValue(t, item)
        for i, value in ipairs(t) do if value==item then return table.remove(t,i) end end
    end
    function string.StartWith(s, prefix) return s:sub(1,#prefix)==prefix end
    function math.Clamp(v, lo, hi) return math.max(lo, math.min(v, hi)) end
    function Angle(p,y,r) return {x=p or 0,y=y or 0,z=r or 0} end
    vector_origin=Vector()
    vector_up=Vector(0,0,1)
    local vec=getmetatable(vector_origin)
    function math.Rand(lo,hi) return (lo+hi)/2 end
    function vec:Length2DSqr() return self.x*self.x+self.y*self.y end
    local make_vector=Vector
    function Vector(x,y,z)
        if isvector(x) then return make_vector(x.x,x.y,x.z) end
        return make_vector(x,y,z)
    end
    function vec:Add(b) self.x=self.x+b.x self.y=self.y+b.y self.z=self.z+b.z end
    function vec:Div(n) self.x=self.x/n self.y=self.y/n self.z=self.z/n end
    function vec:Normalize() self:Div(math.sqrt(self:LengthSqr())) end
    function vec:Cross(b) return Vector(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end
    CAP_DUCK=1 CAP_MOVE_SHOOT=2 CAP_USE=4 CAP_TURN_HEAD=8 CAP_SQUAD=16 CAP_AIM_GUN=32
    COLLISION_GROUP_WORLD=20 COLLISION_GROUP_NPC=9 COLLISION_GROUP_IN_VEHICLE=10 MASK_NPCSOLID=1
    D_HT=1 D_NU=2 D_FR=3 D_LI=4
    function vec.__mul(v,n) return Vector(v.x*n,v.y*n,v.z*n) end
    function vec.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
    function vec:Angle() return Angle() end
    function vec:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
    function vec:LengthSqr() return self:Dot(self) end
    bgNPC.cfg.spawn_danger_groups={}
    bgNPC.CVars={IsRegistered=function() return false end}
""")
load(audit, 'core/sh_util.lua', 'core/sh_class.lua', 'actor/body/sv_body.lua', 'actor/body/sv_nextbot_body.lua',
     'tests/sv_death_lifecycle.lua', 'tests/sv_medics.lua', 'tests/sv_spawn_danger.lua',
     'tests/sv_theft.lua', 'tests/sv_pursuit.lua', 'tests/sv_n2money_drop.lua',
     'tests/sv_conflicts.lua', 'tests/sv_team_damage.lua', 'config/states/sh_sit_chair.lua', 'tests/sv_seating.lua')
audit.execute("""
    local failed=0
    for name, test in SortedPairs(tests) do
        local ok, err=pcall(test, function(value,message) assert(value,message) end)
        if not ok then
            failed=failed+1
            print('FAIL: '..name..': '..tostring(err))
        end
    end
    assert(failed==0, failed..' lifecycle regressions failed')
    print('PASS: '..table.Count(tests)..' server lifecycle regressions')
""")

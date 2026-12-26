bgNPC.cvar = bgNPC.cvar or {}
bgNPC.cvar.bgn_enable = 1
bgNPC.cvar.bgn_debug = 0
bgNPC.cvar.bgn_max_npc = 35
bgNPC.cvar.bgn_dynamic_nodes = 1
bgNPC.cvar.bgn_dynamic_nodes_save_progress = 1
bgNPC.cvar.bgn_dynamic_nodes_radius = 1000
bgNPC.cvar.bgn_spawn_radius = 3000
bgNPC.cvar.bgn_disable_logic_radius = 500
bgNPC.cvar.bgn_spawn_radius_visibility = 2000
bgNPC.cvar.bgn_vehicle_spawn_visibility_radius = 2000
bgNPC.cvar.bgn_actor_unseen_time = 30
bgNPC.cvar.bgn_actor_fov = 1
bgNPC.cvar.bgn_actor_fov_memory = 5
bgNPC.cvar.bgn_wanted_share_position = 1
bgNPC.cvar.bgn_wanted_ignore_fov = 0
bgNPC.cvar.bgn_wanted_detection_radius = 1500
bgNPC.cvar.bgn_spawn_block_radius = 600
bgNPC.cvar.bgn_spawn_period = 0
bgNPC.cvar.bgn_spawn_no_visibility_trace = 0
bgNPC.cvar.bgn_runtime_generator_grid_offset = 200
bgNPC.cvar.bgn_tool_point_editor_autoparent = 1
bgNPC.cvar.bgn_tool_point_editor_autoalignment = 1
bgNPC.cvar.bgn_point_z_limit = 100
bgNPC.cvar.bgn_enable_wanted_mode = 1
bgNPC.cvar.bgn_wanted_time = 30
bgNPC.cvar.bgn_wanted_level = 1
bgNPC.cvar.bgn_wanted_level_up_period = 60
bgNPC.cvar.bgn_cl_disable_hud_local = 0
bgNPC.cvar.bgn_wanted_hud_text = 1
bgNPC.cvar.bgn_wanted_hud_stars = 1
bgNPC.cvar.bgn_wanted_impunity_limit = 5
bgNPC.cvar.bgn_glide_tank_miss_chance = 60
bgNPC.cvar.bgn_wanted_impunity_reduction_period = 10
bgNPC.cvar.bgn_wanted_police_instantly = 1
bgNPC.cvar.bgn_arrest_mode = 1
bgNPC.cvar.bgn_arrest_time = 5
bgNPC.cvar.bgn_arrest_time_limit = 20
bgNPC.cvar.bgn_arrest_car_wait = 6
bgNPC.cvar.bgn_arrest_car_time = 8
bgNPC.cvar.bgn_police_car_kill_time = 30
bgNPC.cvar.bgn_arrest_safe_weapons = 'mlp_hoof,empty,weapon_card,weapon_simrepair,weapon_simremote,weapon_medkit,gmod_tool,gmod_camera,weapon_fists,weapon_physgun,weapon_bugbait,weapon_physcannon'
bgNPC.cvar.bgn_ignore_another_npc = 0
bgNPC.cvar.bgn_react_to_lethal_weapon = 0
bgNPC.cvar.bgn_threat_search = 0
bgNPC.cvar.bgn_team_damage = 0
bgNPC.cvar.bgn_npc_open_doors = 1
bgNPC.cvar.bgn_npc_open_locked_doors = 0
bgNPC.cvar.bgn_corpse_cleanup = 0
bgNPC.cvar.bgn_corpse_cleanup_time = 60
bgNPC.cvar.bgn_spawn_danger = 1
bgNPC.cvar.bgn_bandit_danger_time = 60
bgNPC.cvar.bgn_bandit_danger_radius = 1500
bgNPC.cvar.bgn_medic_danger_time = 60
bgNPC.cvar.bgn_medic_danger_radius = 1500
bgNPC.cvar.bgn_medic_hopeless_chance = 25
bgNPC.cvar.bgn_gang_help_chance = 1
bgNPC.cvar.bgn_gang_war_chance = 0.5
bgNPC.cvar.bgn_ghost_crowd = 0
bgNPC.cvar.bgn_ghost_crowd_max = 40
bgNPC.cvar.bgn_shot_sound_mode = 0
bgNPC.cvar.bgn_cl_disable_halo = 0
bgNPC.cvar.bgn_disable_halo_wanted = 0
bgNPC.cvar.bgn_disable_halo_calling = 0
bgNPC.cvar.bgn_cl_disable_self_halo_wanted = 1
bgNPC.cvar.bgn_enable_dv_support = 1
bgNPC.cvar.bgn_vehicle_cleanup_time = 120
bgNPC.cvar.bgn_vehicle_takeover_delay = 15
bgNPC.cvar.bgn_enable_police_system_support = 1
bgNPC.cvar.bgn_disable_dialogues = 0
bgNPC.cvar.bgn_dialogue_chance = 50
bgNPC.cvar.bgn_tool_draw_distance = 1000
bgNPC.cvar.bgn_tool_point_editor_show_parents = 1
bgNPC.cvar.bgn_actors_teleporter = 1
bgNPC.cvar.bgn_actors_max_teleports = 10
bgNPC.cvar.bgn_tool_seat_offset_pos_x = 0
bgNPC.cvar.bgn_tool_seat_offset_pos_y = 0
bgNPC.cvar.bgn_tool_seat_offset_pos_z = 0
bgNPC.cvar.bgn_tool_seat_offset_angle_x = 0
bgNPC.cvar.bgn_tool_seat_offset_angle_y = 0
bgNPC.cvar.bgn_tool_seat_offset_angle_z = 0
bgNPC.cvar.bgn_cl_draw_npc_path = 0
bgNPC.cvar.bgn_cl_debug_bounds = 1
bgNPC.cvar.bgn_cl_debug_labels = 1
bgNPC.cvar.bgn_cl_debug_summary = 1
bgNPC.cvar.bgn_cl_debug_targets = 1
bgNPC.cvar.bgn_cl_debug_inspector = 1
bgNPC.cvar.bgn_cl_debug_vision = 0
bgNPC.cvar.bgn_cl_debug_history = 1
bgNPC.cvar.bgn_cl_debug_text_scale = 1
bgNPC.debug_settings = {{'mode', 'choice', 0, 0, 2}, {'distance', 'number', 800, 100, 5000}, {'geometry_distance', 'number', 1500, 100, 5000}, {'wh', 'check', 0}, {'overview', 'check', 0}, {'related', 'number', 16, 1, 64}, {'cards', 'number', 8, 1, 16}, {'rate', 'number', 5, 2, 10}, {'seconds', 'number', 30, 1, 30}, {'life', 'number', 2, 0.2, 10}, {'signals', 'check', 1}, {'blockers', 'check', 1}, {'markers', 'check', 1}, {'marker_size', 'number', 12, 2, 48}, {'team_filter', 'text', ''}, {'type_filter', 'text', ''}, {'state_filter', 'text', ''}, {'event_filter', 'text', ''}, {'freeze', 'check', 0}, {'technical', 'check', 0},}
for _, setting in ipairs(bgNPC.debug_settings) do
  bgNPC.cvar['bgn_cl_debug_' .. setting[1]] = setting[3]
end

bgNPC.cvar.bgn_cl_field_view_optimization = 1
bgNPC.cvar.bgn_cl_field_view_optimization_range = 500
bgNPC.cvar.bgn_cl_ambient_sound = 1
bgNPC.cvar.bgn_cl_ghost_crowd = 0
bgNPC.cvar.bgn_cl_ghost_crowd_max = 40
bgNPC.cvar.bgn_cl_voices = 1
bgNPC.cvar.bgn_module_replics_enable = 1
bgNPC.cvar.bgn_module_replics_language = 'auto'
bgNPC.cvar.bgn_module_bio_annihilation_two_replacement = 0
bgNPC.cvar.bgn_module_arccw_weapon_replacement = 0
bgNPC.cvar.bgn_module_arc9_weapon_replacement = 0
-- bgNPC.cvar.bgn_module_mw_weapon_replacement = 0
bgNPC.cvar.bgn_module_tfa_weapon_replacement = 0
bgNPC.cvar.bgn_all_models_random = 0
bgNPC.cvar.bgn_peaceful_mode = 0
bgNPC.cvar.bgn_module_artagdoll = 0
bgNPC.cvar.bgn_module_stormfox2 = 0
bgNPC.cvar.bgn_module_custom_gestures = 0
bgNPC.cvar.bgn_module_tactical_groups = 1
bgNPC.cvar.bgn_module_followers_mod_addon = 1
bgNPC.cvar.bgn_drop_money = 1
bgNPC.cvar.bgn_module_n2money = 1
bgNPC.cvar.bgn_agressive_mode = 0
bgNPC.cvar.bgn_friend_mode = 0
bgNPC.cvar.bgn_brain = 'fsm'
bgNPC.cvar.bgn_actor_body = 'npc'
bgNPC.cvar.bgn_pick_up_weapons = 0
bgNPC.cvar.bgn_nextbot_jump = 0
bgNPC.cvar.bgn_enemy_share_period = 2
bgNPC.cvar.bgn_fight_cooldown = 60
bgNPC.cvar.bgn_settings_rev = 0
bgNPC.cvar.bgn_nav_provider = 'auto'
bgNPC.cvar.bgn_nav_generator_max_nodes = 15000
bgNPC.cvar.bgn_lod_near_radius = 2500
bgNPC.cvar.bgn_walk_quota = 1
bgNPC.cvar.bgn_walk_limit = -1
bgNPC.cvar.bgn_logic_pause = 2
bgNPC.cvar.bgn_logic_active = 1
bgNPC.cvar.bgn_logic_stagger = 0.25
bgNPC.cvar.bgn_scenic = 1
bgNPC.cvar.bgn_scenic_max = 4
bgNPC.cvar.bgn_scenic_period = 30
CreateConVar('bgn_installed', 1, {FCVAR_ARCHIVE, FCVAR_NOTIFY, FCVAR_REPLICATED, FCVAR_SERVER_CAN_EXECUTE}, '')
bgNPC.CVars.Register('bgn_enable', bgNPC.cvar.bgn_enable, 'Toggles the modification activity. 1 - enabled, 0 - disabled (default). While disabled, npc_battle_cleanup handles the bodies itself.')
bgNPC.CVars.Register('bgn_agressive_mode', bgNPC.cvar.bgn_agressive_mode, 'All actors will be hostile towards you.')
bgNPC.CVars.Register('bgn_friend_mode', bgNPC.cvar.bgn_friend_mode, 'All actors will be friendly towards you.')
bgNPC.CVars.Register('bgn_dynamic_nodes_radius', bgNPC.cvar.bgn_dynamic_nodes_radius, '')
bgNPC.CVars.Register('bgn_drop_money', bgNPC.cvar.bgn_drop_money, 'Enables the ability to drop money from NPCs when they die. Invokes hook "BGN_DropMoney". 1 - enabled, 0 - disabled.')
bgNPC.CVars.Register('bgn_module_n2money', bgNPC.cvar.bgn_module_n2money, 'Enables a money drop from the addon "nMoney2 - Sandbox Currency". 1 - enabled, 0 - disabled.')
bgNPC.CVars.Register('bgn_debug', bgNPC.cvar.bgn_debug, 'Turns on debug mode and prints additional information to the console. 1 - enabled, 0 - disabled.')
bgNPC.CVars.Register('bgn_dynamic_nodes_save_progress', bgNPC.cvar.bgn_dynamic_nodes_save_progress, 'If enabled, the automatically-generated movement mesh will not be deleted with each new generation, 1 - enabled, 0 - disabled.')
bgNPC.CVars.Register('bgn_peaceful_mode', bgNPC.cvar.bgn_peaceful_mode, 'Disables any skirmishes between NPCs. They will just walk around so you don\'t feel lonely.. 1 - enabled, 0 - disabled.')
bgNPC.CVars.Register('bgn_module_artagdoll', bgNPC.cvar.bgn_module_artagdoll, 'Allow medics to rescue living Artagdoll casualties.')
bgNPC.CVars.Register('bgn_module_stormfox2', bgNPC.cvar.bgn_module_stormfox2, 'Includes support for the "StormFox2" addon. 1 - enabled, 0 - disabled.')
bgNPC.CVars.Register('bgn_enable_wanted_mode', bgNPC.cvar.bgn_enable_wanted_mode, 'Enables or disables wanted mode.')
bgNPC.CVars.Register('bgn_wanted_time', bgNPC.cvar.bgn_wanted_time, 'The time you need to go through to remove the wanted level.')
bgNPC.CVars.Register('bgn_wanted_level', bgNPC.cvar.bgn_wanted_level, 'Enables or disables the boost wanted level mode.')
bgNPC.CVars.Register('bgn_wanted_level_up_period', bgNPC.cvar.bgn_wanted_level_up_period, 'Every this many seconds a wanted NPC (not a player) gains a wanted level. Needs bgn_wanted_level. The value "0" disables the option.')
bgNPC.CVars.Register('bgn_wanted_hud_text', bgNPC.cvar.bgn_wanted_hud_text, 'Enables or disables the text about wanted time.')
bgNPC.CVars.Register('bgn_wanted_hud_stars', bgNPC.cvar.bgn_wanted_hud_stars, 'Enables or disables drawing of stars in wanted mode.')
bgNPC.CVars.Register('bgn_wanted_impunity_limit', bgNPC.cvar.bgn_wanted_impunity_limit, 'Sets the number of kills, on reaching which you are guaranteed to get a wanted level. The value "0" disables the option.')
bgNPC.CVars.Register('bgn_glide_tank_miss_chance', bgNPC.cvar.bgn_glide_tank_miss_chance, 'Chance (0-100) that a BGN-controlled Glide Rhino fires beside its target.')
bgNPC.CVars.Register('bgn_wanted_impunity_reduction_period', bgNPC.cvar.bgn_wanted_impunity_reduction_period, 'Sets the wanted in seconds after which players have their kill limit reduced by 1 number. The value "0" disables the option.')
bgNPC.CVars.Register('bgn_wanted_police_instantly', bgNPC.cvar.bgn_wanted_police_instantly, 'If enabled, you instantly get a wanted level when killing actors from the "police" team.')
bgNPC.CVars.Register('bgn_max_npc', bgNPC.cvar.bgn_max_npc, 'The maximum number of background NPCs on the map.')
bgNPC.CVars.Register('bgn_spawn_radius', bgNPC.cvar.bgn_spawn_radius, 'NPC spawn radius relative to the player.')
bgNPC.CVars.Register('bgn_disable_logic_radius', bgNPC.cvar.bgn_disable_logic_radius, 'Determines at what distance the NPC will disable logic for optimization purposes')
bgNPC.CVars.Register('bgn_spawn_radius_visibility', bgNPC.cvar.bgn_spawn_radius_visibility, 'Twice the wanted NPC tracking distance. NPCs leave the wanted list after 15 seconds outside every player view zone without police detection or pursuit. Obstacles are ignored.')
bgNPC.CVars.Register('bgn_vehicle_spawn_visibility_radius', bgNPC.cvar.bgn_vehicle_spawn_visibility_radius, 'Within this distance in front of a player DV vehicles spawn only when the whole car body is hidden behind cover. Affects vehicles only.')
bgNPC.CVars.Register('bgn_actor_unseen_time', bgNPC.cvar.bgn_actor_unseen_time, 'Seconds unseen before removal or teleportation. Capped at 2 seconds outside all player spawn radii while driving above 200 units/s. 0 allows immediate recycling out of sight.')
bgNPC.CVars.Register('bgn_actor_fov', bgNPC.cvar.bgn_actor_fov, 'Require actors to face players for initial detection.')
bgNPC.CVars.Register('bgn_actor_fov_memory', bgNPC.cvar.bgn_actor_fov_memory, 'Seconds of all-round sight after threat contact.', 0, 60)
bgNPC.CVars.Register('bgn_wanted_share_position', bgNPC.cvar.bgn_wanted_share_position, 'Let police approach a wanted player spotted by residents.')
bgNPC.CVars.Register('bgn_wanted_ignore_fov', bgNPC.cvar.bgn_wanted_ignore_fov, 'Detect wanted players in any direction with clear sight.')
bgNPC.CVars.Register('bgn_wanted_detection_radius', bgNPC.cvar.bgn_wanted_detection_radius, 'Distance at which residents can see a wanted target and keep the wanted timer active.')
bgNPC.CVars.Register('bgn_spawn_block_radius', bgNPC.cvar.bgn_spawn_block_radius, 'Prohibits spawning NPCs within a given radius. Must not be more than the parameter - bgn_spawn_radius_ray_tracing. 0 - Disable checker')
bgNPC.CVars.Register('bgn_spawn_no_visibility_trace', bgNPC.cvar.bgn_spawn_no_visibility_trace, 'Skip the cover trace for pedestrian spawn points: a point in any player\'s field of view is rejected even when it is hidden behind an obstacle. 1 - enabled, 0 - disabled (default).')
bgNPC.CVars.Register('bgn_spawn_period', bgNPC.cvar.bgn_spawn_period, 'Pause between actor spawner passes. Changes apply immediately.')
bgNPC.CVars.Register('bgn_point_z_limit', bgNPC.cvar.bgn_point_z_limit, 'Height limit between points. Used to correctly define child points.')
bgNPC.CVars.Register('bgn_arrest_mode', bgNPC.cvar.bgn_arrest_mode, 'Includes a player arrest module. Attention! It won\'t do anything in the sandbox. By default, there is only a DarkRP compatible hook. If you activate this module in an unsupported gamemode, then after the arrest the NPCs will exclude you from the list of targets.')
bgNPC.CVars.Register('bgn_arrest_time', bgNPC.cvar.bgn_arrest_time, 'Sets the time allotted for your detention.')
bgNPC.CVars.Register('bgn_arrest_time_limit', bgNPC.cvar.bgn_arrest_time_limit, 'Sets how long the police will ignore you during your arrest. If you refuse to obey after the lapse of time, they will start shooting at you.')
bgNPC.CVars.Register('bgn_arrest_car_wait', bgNPC.cvar.bgn_arrest_car_wait, 'A player standing still in a car with the police at it for this many seconds: they start breaking into the car. 0 - disabled.')
bgNPC.CVars.Register('bgn_arrest_car_time', bgNPC.cvar.bgn_arrest_car_time, 'Seconds the police take to break into the car; the player still there is then arrested.')
bgNPC.CVars.Register('bgn_police_car_kill_time', bgNPC.cvar.bgn_police_car_kill_time, 'Seconds the police may fail to kill an actor in a car, counted from their first hit; after that their next hit kills. 0 - disabled.')
bgNPC.CVars.Register('bgn_arrest_safe_weapons', bgNPC.cvar.bgn_arrest_safe_weapons, 'Comma-separated weapon classes that do not count as being armed (police weapon choice and threat search).')
bgNPC.CVars.Register('bgn_team_damage', bgNPC.cvar.bgn_team_damage, 'Actors of one team damage each other (they still never fight back). 1 - enabled, 0 - disabled.')
bgNPC.CVars.Register('bgn_npc_open_doors', bgNPC.cvar.bgn_npc_open_doors, 'Actors open closed doors on their way. 1 - enabled, 0 - disabled.')
bgNPC.CVars.Register('bgn_ghost_crowd', bgNPC.cvar.bgn_ghost_crowd, 'EXPERIMENTAL. The server runs the ghost crowd: every player sees the same ghosts, and a ghost you walk up to becomes a real NPC. The client ghost crowd settings then do nothing.')
bgNPC.CVars.Register('bgn_ghost_crowd_max', bgNPC.cvar.bgn_ghost_crowd_max, 'The most server ghosts at once, shared between the players.')
bgNPC.CVars.Register('bgn_corpse_cleanup', bgNPC.cvar.bgn_corpse_cleanup, 'Bodies of dead actors fade out after bgn_corpse_cleanup_time seconds (a medic or an officer busy with a body gets their time first). npc_battle_cleanup leaves these bodies to this setting. 1 - enabled, 0 - disabled.')
bgNPC.CVars.Register('bgn_corpse_cleanup_time', bgNPC.cvar.bgn_corpse_cleanup_time, 'Seconds the body of a dead actor stays (bgn_corpse_cleanup).')
bgNPC.CVars.Register('bgn_spawn_danger', bgNPC.cvar.bgn_spawn_danger, 'Enable danger zones for spawning and medic dispatch.')
bgNPC.CVars.Register('bgn_bandit_danger_time', bgNPC.cvar.bgn_bandit_danger_time, 'Seconds to block bandit spawns after a death. 0 disables the restriction.')
bgNPC.CVars.Register('bgn_bandit_danger_radius', bgNPC.cvar.bgn_bandit_danger_radius, 'Spawn restriction radius around a killed bandit.')
bgNPC.CVars.Register('bgn_medic_danger_time', bgNPC.cvar.bgn_medic_danger_time, 'Seconds medics avoid an area where a medic was killed, or until the killer dies. 0 disables the restriction.')
bgNPC.CVars.Register('bgn_medic_danger_radius', bgNPC.cvar.bgn_medic_danger_radius, 'Radius around a killed medic where medics cannot spawn or answer calls.')
bgNPC.CVars.Register('bgn_gang_help_chance', bgNPC.cvar.bgn_gang_help_chance, 'Obsolete compatibility setting. Visible gang members always help; this value is ignored.')
bgNPC.CVars.Register('bgn_gang_war_chance', bgNPC.cvar.bgn_gang_war_chance, 'Percent chance per 10 seconds that a calm gang member starts a fight with a rival gang member nearby. 0 disables gang wars.')
bgNPC.CVars.Register('bgn_medic_hopeless_chance', bgNPC.cvar.bgn_medic_hopeless_chance, 'Percent of ordinary deaths the medics cannot save. Explosions and point-blank shots are always hopeless.')
bgNPC.CVars.Register('bgn_npc_open_locked_doors', bgNPC.cvar.bgn_npc_open_locked_doors, 'Actors unlock and open locked doors too (needs bgn_npc_open_doors). 1 - enabled, 0 - disabled.')
bgNPC.CVars.Register('bgn_ignore_another_npc', bgNPC.cvar.bgn_ignore_another_npc, 'If this parameter is active, then NPCs will ignore any other spawned NPCs.')
bgNPC.CVars.Register('bgn_react_to_lethal_weapon', bgNPC.cvar.bgn_react_to_lethal_weapon, 'Residents and police react to visible learned lethal weapons within 800 units, once per second. Learning stays enabled when this setting is off.')
bgNPC.CVars.Register('bgn_threat_search', bgNPC.cvar.bgn_threat_search, 'An ally who sees a kill but not the killer panics (residents) or searches for the threat (police, gangs). 1 - enabled, 0 - disabled.')
bgNPC.CVars.Register('bgn_shot_sound_mode', bgNPC.cvar.bgn_shot_sound_mode, 'If enabled, then NPCs will react to the sound of a shot as if someone was shooting at an ally. (Warning: this function is experimental and not recommended for use)')
bgNPC.CVars.Register('bgn_disable_halo_calling', bgNPC.cvar.bgn_disable_halo_calling, 'Disable halo for actors calling the police.')
bgNPC.CVars.Register('bgn_disable_halo_wanted', bgNPC.cvar.bgn_disable_halo_wanted, 'Disable halo for wanted entities.')
bgNPC.CVars.Register('bgn_enable_dv_support', bgNPC.cvar.bgn_enable_dv_support, 'Includes compatibility with the "DV" addon and forces NPCs to use vehicles.')
bgNPC.CVars.Register('bgn_vehicle_takeover_delay', bgNPC.cvar.bgn_vehicle_takeover_delay, 'Seconds after a driver dies before a nearby actor can recover the car. 0 disables recovery.')
bgNPC.CVars.Register('bgn_vehicle_cleanup_time', bgNPC.cvar.bgn_vehicle_cleanup_time, 'Seconds without a driver or without moving beyond 128 units before an unseen BGN vehicle can be removed. 0 disables this cleanup.')
bgNPC.CVars.Register('bgn_enable_police_system_support', bgNPC.cvar.bgn_enable_police_system_support, 'Enables compatibility with the "Police System" addon and overrides the default arrest method.')
bgNPC.CVars.Register('bgn_disable_dialogues', bgNPC.cvar.bgn_disable_dialogues, 'Activate this if you want to disable dialogues between NPCs.')
bgNPC.CVars.Register('bgn_dialogue_chance', bgNPC.cvar.bgn_dialogue_chance, 'Percent chance to look for partners after choosing dialogue. 100 preserves the original behavior.', 0, 100)
bgNPC.CVars.Register('bgn_actors_teleporter', bgNPC.cvar.bgn_actors_teleporter, 'Instead of removing the NPC after losing it from the players field of view, it will teleport to the nearest point. This will create the effect of a more populated city. Disable this option if you notice dropped frames.')
bgNPC.CVars.Register('bgn_actors_max_teleports', bgNPC.cvar.bgn_actors_max_teleports, 'How many NPCs can be teleported in one second. The larger the number, the more calculations will be performed. The teleport is calculated for each actor individually, without waiting for the teleport of another actor from his group.')
bgNPC.CVars.Register('bgn_module_replics_language', bgNPC.cvar.bgn_module_replics_language, 'Language of the NPC phrases: auto (game language), english, russian.')
bgNPC.CVars.Register('bgn_module_replics_enable', bgNPC.cvar.bgn_module_replics_enable, 'Enables or disables NPC text replics.')
bgNPC.CVars.Register('bgn_module_bio_annihilation_two_replacement', bgNPC.cvar.bgn_module_bio_annihilation_two_replacement, '1 - Enable "BA2" addon support. 0 - disable.')
bgNPC.CVars.Register('bgn_dynamic_nodes', bgNPC.cvar.bgn_dynamic_nodes, '1 - Enable dynamic movement mesh. 0 - disable.')
bgNPC.CVars.Register('bgn_module_arccw_weapon_replacement', bgNPC.cvar.bgn_module_arccw_weapon_replacement, '1 - includes the replacement of weapons. 0 - disables.')
bgNPC.CVars.Register('bgn_module_arc9_weapon_replacement', bgNPC.cvar.bgn_module_arc9_weapon_replacement, '1 - includes the replacement of weapons. 0 - disables.')
-- bgNPC.CVars.Register('bgn_module_mw_weapon_replacement', bgNPC.cvar.bgn_module_mw_weapon_replacement,
-- 	FCVAR_ARCHIVE, '1 - includes the replacement of weapons. 0 - disables.')
--
bgNPC.CVars.Register('bgn_module_tfa_weapon_replacement', bgNPC.cvar.bgn_module_tfa_weapon_replacement, '1 - includes the replacement of weapons. 0 - disables.')
bgNPC.CVars.Register('bgn_module_custom_gestures', bgNPC.cvar.bgn_module_custom_gestures, '1 - Enable custom gestures animations. 0 - disables.')
bgNPC.CVars.Register('bgn_module_tactical_groups', bgNPC.cvar.bgn_module_tactical_groups, '1 - Enable tactical groups. 0 - disables.')
bgNPC.CVars.Register('bgn_module_followers_mod_addon', bgNPC.cvar.bgn_module_followers_mod_addon, '1 - Enable sopport addon "Followers Mod". 0 - disables.')
bgNPC.CVars.Register('bgn_all_models_random', bgNPC.cvar.bgn_all_models_random, '1 - makes any NPCs with random models from the list. 0 - disables.')
bgNPC.CVars.Register('bgn_runtime_generator_grid_offset', bgNPC.cvar.bgn_runtime_generator_grid_offset, 'Offset between points for grid generation')
-- Created by their systems on the server too (same defaults); registered here so the settings window can change them.
bgNPC.CVars.Register('bgn_brain', bgNPC.cvar.bgn_brain, 'Background NPCs: actor brain type (fsm - the classic one, goap - smarter fights, auto - goap for armed actors)')
bgNPC.CVars.Register('bgn_actor_body', bgNPC.cvar.bgn_actor_body, 'Background NPCs: actor body (npc - regular game NPCs, nextbot - requires a movement network; auto = npc)')
bgNPC.CVars.Register('bgn_fight_cooldown', bgNPC.cvar.bgn_fight_cooldown, 'Seconds after a skirmish starts during which actors nearby ignore calls to protect their own against another attacker (new events only; a player or a non-actor NPC/NextBot attacker is never blocked). Default 60, 0 - disabled.')
bgNPC.CVars.Register('bgn_enemy_share_period', bgNPC.cvar.bgn_enemy_share_period, 'Every N seconds an actor that fights someone tells the teammates around it who see it about the enemy. 0 - disabled.')
bgNPC.CVars.Register('bgn_nextbot_jump', bgNPC.cvar.bgn_nextbot_jump, 'NextBot actors jump when stuck and when a car hits them. 1 - enabled, 0 - disabled (they unstick by teleport instead).')
bgNPC.CVars.Register('bgn_pick_up_weapons', bgNPC.cvar.bgn_pick_up_weapons, 'Unarmed actors in danger run to a dropped weapon, take it and fight (state pick_up_weapon). 1 - enabled, 0 - disabled (the old behavior).')
-- Settings revision: 0 - the settings were never reset to the classic defaults (see systems/sv_settings_migration.lua)
bgNPC.CVars.Register('bgn_settings_rev', bgNPC.cvar.bgn_settings_rev, 'Internal: settings revision. Do not change.')
bgNPC.CVars.Register('bgn_nav_provider', bgNPC.cvar.bgn_nav_provider, 'Background NPCs: navigation source (auto, navmesh, nodegraph, custom)')
bgNPC.CVars.Register('bgn_nav_generator_max_nodes', bgNPC.cvar.bgn_nav_generator_max_nodes, 'Background NPCs: node limit of the generator')
bgNPC.CVars.Register('bgn_logic_pause', 2, 'Distant actor pause duration in seconds')
bgNPC.CVars.Register('bgn_logic_active', 1, 'Distant actor active window in seconds')
bgNPC.CVars.Register('bgn_logic_stagger', 0.25, 'Actor cycle phase offset in seconds')
bgNPC.CVars.Register('bgn_lod_near_radius', bgNPC.cvar.bgn_lod_near_radius, 'Background NPCs: actors closer than this to a player get full updates')
bgNPC.CVars.Register('bgn_walk_quota', bgNPC.cvar.bgn_walk_quota, 'Background NPCs: idle walkers take turns walking so only a few walk at once. 1 - enabled, 0 - disabled.')
bgNPC.CVars.Register('bgn_walk_limit', bgNPC.cvar.bgn_walk_limit, 'Background NPCs: actors of the walk state that walk at once (-1 auto by map collision cost, 0 no limit)')
bgNPC.CVars.Register('bgn_scenic', bgNPC.cvar.bgn_scenic, 'Staged scenes (people in a queue, an arrest, a couple on a couch...) appear on the map. 1 - enabled, 0 - disabled.')
bgNPC.CVars.Register('bgn_scenic_max', bgNPC.cvar.bgn_scenic_max, 'The most scenic scenes on the map at once.')
bgNPC.CVars.Register('bgn_scenic_period', bgNPC.cvar.bgn_scenic_period, 'Seconds between two tries to put a new scenic scene on the map.')
for id, scene in pairs(bgNPC.cfg.scenic) do
  if (scene.weight or 10) > 0 then bgNPC.CVars.Register('bgn_scenic_' .. id, 1, 'Allow automatic spawning of scenic scene: ' .. id) end
end

for actor_type in pairs(bgNPC.cfg.actors) do
  if istable(bgNPC.Config.GetActor(actor_type).carry_items) then bgNPC.CVars.Register('bgn_carry_items_' .. actor_type, 1, 'Allow carried items on newly spawned actors: ' .. actor_type) end
end

for npcType, v in pairs(bgNPC.cfg.actors) do
  local enabled = 0
  if v.enabled then enabled = 1 end
  bgNPC.CVars.Register('bgn_npc_type_' .. npcType, enabled)
end

for npcType, v in pairs(bgNPC.cfg.actors) do
  bgNPC.CVars.Register('bgn_npc_type_max_' .. npcType, bgNPC.Config.GetFullness(npcType))
end

for npcType, v in pairs(bgNPC.cfg.actors) do
  bgNPC.CVars.Register('bgn_disable_weapon_' .. npcType, 0)
end

for npcType, v in pairs(bgNPC.cfg.actors) do
  local max_vehicle = v.max_vehicle or 0
  bgNPC.CVars.Register('bgn_npc_vehicle_max_' .. npcType, max_vehicle)
end

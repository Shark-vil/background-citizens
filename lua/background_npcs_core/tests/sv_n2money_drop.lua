bgNPC.Test.Add('n2money.missing_addon_does_not_load_model_on_death', function(check)
  local drop, lookups, spawned
  for _, mode in ipairs({'absent', 'css', 'clipboard'}) do
    local installed = mode ~= 'absent'
    lookups, spawned = 0, nil
    local env = setmetatable({
      engine = {ActiveGamemode = function() return 'darkrp' end},
      GetConVar = function()
        return {
          GetBool = function() return true end
        }
      end,
      hook = {
        Add = function(_, _, callback) drop = callback end,
        Remove = function() drop = nil end
      },
      nMoneyServerSettings = {NO_CSS_MODE = mode == 'clipboard' and 1 or 0},
      scripted_ents = {
        GetStored = function() return installed or nil end
      },
      util = {
        IsValidModel = function()
          lookups = lookups + 1
          return true
        end
      },
      ents = {
        Create = function(class)
          spawned = class
          return {
            SetPos = function() end,
            Spawn = function() end,
            SetNWString = function() end
          }
        end
      },
      IsValid = function(ent) return ent ~= nil end,
      bgNPC = {
        Util = {
          EntityTimer = function() end
        }
      }
    }, {
      __index = _G
    })

    setfenv(assert(CompileFile('background_npcs_core/modules/sv_n2money_drop.lua')), env)()
    drop(nil, vector_origin, 5)
    check(not spawned and lookups == 0, 'DarkRP pays once through its own hook')
    env.engine.ActiveGamemode = function() return 'sandbox' end
    drop(nil, vector_origin, 5)
    if mode == 'clipboard' then
      check(lookups == 0 and spawned == 'ent_money', 'clipboard mode has no CSS dependency')
    elseif installed then
      check(lookups == 1 and spawned == 'ent_money', 'installed nMoney2 still validates its model and drops money')
    else
      check(lookups == 0 and spawned == nil and drop == nil, 'missing nMoney2 must not look up the CSS model on death')
    end
  end
end)

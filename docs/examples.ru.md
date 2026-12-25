# Примеры интеграции на GLua

В этих примерах расширение подключается к текущему Core из отдельного аддона. Каталог `lua/background_npcs_core/custom_modules/postload/` находится внутри этого аддона. Серверные файлы имеют префикс `sv_`. Перезагрузите карту после установки файла, удалите его и снова перезагрузите карту, чтобы убрать расширение. [Порядок загрузки](architecture.md#load-sequence) · [Хуки](reference/hooks.md)

- <a id="_2"></a>[Настройка плотности](tutorials/Change%20basic%20configuration.md#change-the-crowd)
- <a id="_3"></a>[Настройка языка](systems/voices.md)
- <a id="_4"></a>[Изменение моделей и поведения](tutorials/Modification-of-Existing-NPCs.md)
- <a id="_5"></a>[Шаблон Town guard](tutorials/Creating-Custom-NPCs.md)

## Найти актора и изменить имя { #_6 }

Код для серверного `custom_modules/postload/sv_mytown_inspect.lua`. Команду запускает только администратор или серверная консоль:

```lua
concommand.Add('mytown_inspect', function(ply)
    if IsValid(ply) and not (ply:IsAdmin() or ply:IsSuperAdmin()) then return end
    local actor = bgNPC.Actors.GetFirst()
    if not actor or not actor:IsValid() then
        print('No actors spawned yet')
        return
    end
    local npc = actor:GetNPC()
    if not IsValid(npc) then return end
    actor:SetName('Town resident')
    print(actor:GetType(), npc:GetPos())
end)
```

## Отследить смену тела водителя { #_7 }

В файле своего аддона `lua/background_npcs_core/custom_modules/postload/sv_fleet.lua` выведите идентификатор при посадке и выходе. На сервере с [транспортом DV](systems/vehicles.md) у разных сущностей появится один и тот же UID.

```lua
hook.Add('BGN_ActorEntityChanged', 'TownFleet.Body', function(actor, old, new)
    -- Старая сущность уже может быть NULL.
    if not IsValid(new) then return end
    print(actor.uid, old, new:GetClass())
end)
```

## Отклонить спавн { #_8 }

В том же файле SERVER запретите спавн жителей в сфере радиусом 256 юнитов вокруг начала координат карты. В остальных случаях возвращайте nil, чтобы не мешать проверкам погоды и другим обработчикам. При отказе `bgNPC:SpawnActor` возвращает nil.

```lua
hook.Add('BGN_OnValidSpawnActor', 'TownFleet.KeepClear', function(kind, data, class, pos)
    if kind == 'citizen' and pos:DistToSqr(vector_origin) <= 256 * 256 then
        return true -- Отмена до создания сущности.
    end
end)
```

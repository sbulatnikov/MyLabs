--------------------------------------------------------------------------------
-- MyLabs / Main.lua — запуск, события, реакции, команды чата:
--   /mylabs            — открыть или закрыть окно
--   /mylabs auto off   — выключить автоматику (сбор, запуск, сундучки); /mylabs auto on — включить
--   /mylabs reset      — забыть рога текущего персонажа (строки соберутся заново из разговоров)
--------------------------------------------------------------------------------
local UI, C = ML.UI, ML.Core
local started = false

-- Кнопка может прислать реакцию дважды: при нажатии (active = true) и при
-- отпускании (active = false). Обрабатываем щелчок один раз.
local pressed = {}
local function Click( name, fn )
	return function( params )
		local w = params.widget
		local key = name .. ":" .. tostring( w and w:GetInstanceId() or params.sender )
		if params.active == true then
			pressed[ key ] = true
		elseif params.active == false and pressed[ key ] then
			pressed[ key ] = nil
			return
		end
		fn( params )
	end
end

-- щелчок по кнопке сразу после перетаскивания окно не открывает
local dragEnd = nil
local function ButtonDragMoved()
	local id = DnD.Dragging
	local w = id and DnD.Widgets and DnD.Widgets[ id ]
	if not w or w.wtMovable:GetName() ~= "MLHost" then return false end
	local p, r = DnD.Place, DnD.Reset
	return ( p and r and ( p.posX ~= r.posX or p.posY ~= r.posY ) ) and true or false
end

local function OnMain()
	if ButtonDragMoved() then return end
	if dragEnd and ML.tick - dragEnd <= 1 then
		dragEnd = nil
		return
	end
	dragEnd = nil
	UI.ToggleWindow()
end

local CLICKS = {
	ml_main = OnMain,
	ml_close = function() UI.ShowWindow( false ) end,
	ml_char = UI.OnChar,
	ml_assign = UI.OnAssign,
	ml_chest = UI.OnChest,
	ml_menu_pick = UI.OnMenuPick,
	ml_menu_close = UI.CloseMenu,
}

local function OnSecond()
	ML.tick = ML.tick + 1
	C.OnSecond()
	UI.OnSecond()
end

--@debug
-- Разведка (только отладочная сборка): что игра отдаёт по сражениям — посещения за день и неделю,
-- лимиты, тип «грабительский налёт». Нужна, чтобы понять, откуда брать число ограблений.
local function BattleLine( id )
	local info = matchMaking.GetEventInfo( id )
	if type( info ) ~= "table" then return "id=" .. tostring( id ) .. ": описания нет", false end
	local kinds = {}
	if type( info.eventType ) == "table" then
		for k, _ in pairs( info.eventType ) do kinds[ #kinds + 1 ] = tostring( k ) end
	end
	local pillage = type( info.eventType ) == "table" and info.eventType.pillage ~= nil
	return "«" .. ML.Text( info.name ) .. "» тип=" .. table.concat( kinds, "+" )
		.. " сегодня=" .. tostring( info.todayVisits ) .. "/" .. tostring( info.maxVisitsPerDay )
		.. " неделя=" .. tostring( info.weeklyVisits ) .. "/" .. tostring( info.maxVisitsPerWeek )
		.. " сложность=" .. ML.Text( info.difficulty ) .. " (" .. tostring( info.sysDifficultyMode ) .. ")"
		.. " механика=" .. tostring( info.mechanicsType )
		.. " доступно=" .. tostring( info.isAvailable ) .. " причина=" .. tostring( info.sysCause )
		.. " id=" .. tostring( id ), pillage
end

local function BattlesDump( why, all )
	local valid = matchMaking.IsEventListValid()
	ML.Log( "сражения (" .. why .. "): можно пользоваться=" .. tostring( matchMaking.CanUseMatchMaking() ) .. ", список получен=" .. tostring( valid ) )
	if not valid then return end
	local ids = matchMaking.GetEvents()
	if type( ids ) ~= "table" then
		ML.Log( "сражения: GetEvents вернул " .. tostring( ids ) )
		return
	end
	local total, shown = 0, 0
	for _, id in pairs( ids ) do
		total = total + 1
		local line, pillage = BattleLine( id )
		if all or pillage then
			shown = shown + 1
			ML.Log( ( pillage and "НАЛЁТ " or "сражение " ) .. line )
		end
	end
	ML.Log( "сражения: всего " .. total .. ", выписано " .. shown .. ( all and "" or " (только налёты; все — /mylabs battles)" ) )
end

local function OnBattlesChanged()
	BattlesDump( "список изменился", false )
end

local function OnBattleVisits( p )
	local line, pillage = BattleLine( p.eventId )
	ML.Log( "посещения изменились: " .. ( pillage and "НАЛЁТ " or "" ) .. line )
end

-- /mylabs battles: просим игру присылать список сражений и выписываем его целиком
local function BattlesCommand()
	if matchMaking.CanUseMatchMaking() then matchMaking.ListenEvents( true ) end
	BattlesDump( "команда", true )
	ML.Chat( "сражения выписаны в Personal\\Logs\\mods.txt" )
end
--@end

local function OnSlash( p )
	local text = ML.Lower( ML.Trim( ML.S( p.text ) ) )
	if string.sub( text, 1, 7 ) ~= "/mylabs" then return end
	local rest = ML.Trim( string.sub( text, 8 ) )
	if rest == "" then
		UI.ToggleWindow()
	elseif rest == "auto on" or rest == "auto off" then
		ML.db.auto = rest == "auto on"
		C.Changed()
		ML.Chat( ML.db.auto and "автоматика включена: сбор и запуск при разговоре с рогом, открытие сундучков"
			or "автоматика выключена: аддон только записывает то, что видит" )
		if ML.db.auto then C.ChestSoon( 0 ) end
	elseif rest == "reset" then
		C.ForgetHorns()
		ML.Chat( "рога этого персонажа забыты. Поговорите с каждым рогом — строки соберутся заново" )
	--@debug
	elseif rest == "debug" then
		ML.DEBUG = not ML.DEBUG
		C.Changed()
		ML.Chat( "отладка " .. ( ML.DEBUG and "включена: Personal\\Logs\\mods.txt" or "выключена" ) )
	elseif rest == "battles" then
		BattlesCommand()
	--@end
	else
		ML.Chat( "версия " .. ML.VERSION .. ". /mylabs — окно; /mylabs auto on|off — автоматика; /mylabs reset — забыть рога персонажа" )
	end
end

local function On( ev, fn )
	common.RegisterEventHandler( fn, ev )
end

-- AOPanel: подписки ставятся до появления аватара, а кнопка - после готовности UI.
local panelReady, panelSeen, panelRegistered = false, false, false
local panelNames = { "UserAddon/AOPanelMod", "UserAddon/AOPanel", "UserAddon/AOPanelModFetish" }

local function PanelLoaded()
	for _, name in ipairs( panelNames ) do
		local info = common.GetAddonInfo( name )
		-- Ожидаем: панель не установлена или выключена - оставляем отдельную кнопку.
		if info and info.state == ADDON_STATE_LOADED then return true end
	end
	return false
end

-- Панель копирует дескриптор и пересоздаёт контейнер при изменении настроек.
-- При снятой галочке Show контейнер скрыт или с самого входа отсутствует.
local panelSlot
local function WatchSlot( slot )
	if panelSlot and panelSlot:IsValid() then
		if slot and panelSlot:GetInstanceId() == slot:GetInstanceId() then return end
		panelSlot:SetOnShowNotification( false )
	end
	panelSlot = slot
	if slot then slot:SetOnShowNotification( true ) end
end

local function SyncPanel()
	if not panelRegistered then return end
	for _, name in ipairs( panelNames ) do
		local form = common.GetAddonMainForm( name )
		-- Ожидаем: другая версия панели или форма ещё не создана — проверим снова на секундном событии.
		local main = form and form:GetChildUnchecked( "MainPanel", false )
		if main then
			local slot = main:GetChildUnchecked( "MyLabs", false )
			WatchSlot( slot )
			ML.Show( ML.W( "MLHost" ), not slot or not slot:IsVisible() )
			return
		end
	end
	WatchSlot( nil )
	local info = common.GetAddonInfo( "UserAddon/AOPanelModFetish" )
	ML.Show( ML.W( "MLHost" ), info and info.state == ADDON_STATE_LOADED or false )
end
-- Пересоздание кнопки не всегда сопровождается событием видимости старого виджета.
local function CheckPanel()
	if panelRegistered and ( not panelSlot or not panelSlot:IsValid() ) then SyncPanel() end
end

common.RegisterEventHandler( function( p )
	if panelSlot and panelSlot:IsValid() and p.widget and p.widget:IsValid()
		and p.widget:GetInstanceId() == panelSlot:GetInstanceId() then SyncPanel() end
end, "EVENT_WIDGET_SHOW_CHANGED" )

local function PanelRegister()
	if not panelReady then return end
	common.SendUserModsEvent( "AOPANEL_SEND_ADDON", {
		name = "MyLabs", sysName = "MyLabs",
		param = { ptype = "button", size = 26, icon = ML.W( "AOPanelIcon" ),
			header = { val = userMods.ToWString( "" ) } }
	} )
	panelRegistered = true
	SyncPanel()
end

local function PanelStart()
	panelSeen = true
	PanelRegister() -- повторный START означает, что панель пересоздала свои кнопки
end

local function PanelState( p )
	if p.name == "UserAddon/MyLabs" and ( p.state == ADDON_STATE_UNLOADING or p.state == ADDON_STATE_RELOADING ) then
		panelRegistered = false
		WatchSlot( nil )
		return
	end
	if p.name ~= panelNames[ 1 ] and p.name ~= panelNames[ 2 ] and p.name ~= panelNames[ 3 ] then return end
	if p.state == ADDON_STATE_LOADED then
		panelSeen = true
		if not panelRegistered then PanelRegister() end
	elseif p.state == ADDON_STATE_UNLOADING or p.state == ADDON_STATE_NOT_LOADED
		or p.state == ADDON_STATE_NOT_INITED or p.state == ADDON_STATE_RELOADING then
		panelSeen, panelRegistered = false, false
		WatchSlot( nil )
		if panelReady then ML.Show( ML.W( "MLHost" ), true ) end
	end
end

local function InitPanel()
	panelReady = true
	if panelSeen or PanelLoaded() then PanelRegister() end
end

common.RegisterEventHandler( PanelStart, "AOPANEL_START" )
common.RegisterEventHandler( PanelState, "EVENT_ADDON_LOAD_STATE_CHANGED" )
common.RegisterEventHandler( function( p )
	if panelReady and p.sender == "MyLabs" then UI.ToggleWindow() end
end, "AOPANEL_BUTTON_LEFT_CLICK" )


local function Start()
	if started then return end
	started = true
	C.Init()
	UI.Init()
	C.OnChanged( UI.Invalidate )

	ML.MoveWindowPlaces()
	DnD.Init( ML.W( "MLHost" ), ML.W( "MLButton" ), true, true )
	DnD.Init( ML.W( "MLWindow" ), ML.W( "Header" ), true, true )
	local stop = DnD.StopDragging
	DnD.StopDragging = function( ... )
		if ButtonDragMoved() then dragEnd = ML.tick end
		return stop( ... )
	end

	for name, fn in pairs( CLICKS ) do common.RegisterReactionHandler( Click( name, fn ), name ) end

	On( "EVENT_SECOND_TIMER", function() CheckPanel() OnSecond() end )
	On( "EVENT_UNKNOWN_SLASH_COMMAND", OnSlash )
	On( "EVENT_INTERACTION_STARTED", C.OnInteraction )
	On( "EVENT_CURRENCY_VALUE_CHANGED", C.OnCurrency )
	On( "EVENT_CONTAINER_ITEM_ADDED", C.OnItemAdded )
	On( "EVENT_CONTAINER_ITEM_CHANGED", C.OnItemChanged )
	On( "EVENT_CONTAINER_ITEM_REMOVED", C.OnItemRemoved )
	On( "EVENT_AVATAR_CLIENT_ZONE_CHANGED", C.OnZoneChanged )
	On( "EVENT_MATCH_MAKING_EVENTS_AVAILABILITY_CHANGED", C.OnBattlesAvailability )
	On( "EVENT_MATCH_MAKING_EVENT_ADDED", C.OnVisitsChanged )
	On( "EVENT_MATCH_MAKING_EVENTS_CHANGED", C.ReadVisits )
	On( "EVENT_MATCH_MAKING_EVENT_VISITS_CHANGED", C.OnVisitsChanged )
	C.ListenVisits()

	UI.Render()
	ML.Log( "MyLabs " .. ML.VERSION .. " загружен" .. ( ML.db.auto and "" or ", автоматика выключена" ) ) --@debug
	--@debug
	On( "EVENT_MATCH_MAKING_EVENTS_CHANGED", OnBattlesChanged )
	On( "EVENT_MATCH_MAKING_EVENT_VISITS_CHANGED", OnBattleVisits )
	BattlesDump( "запуск", false )
	--@end
	InitPanel()
end

common.RegisterEventHandler( Start, "EVENT_AVATAR_CREATED" )
if avatar.IsExist() then Start() end

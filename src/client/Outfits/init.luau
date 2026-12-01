--!strict
--[[
	Outfits — the outfit shop: real Roblox catalogue items to try on and buy.

		Outfits.open()      -- opens the panel and turns the camera to face you
		Outfits.close()
		Outfits.isOpen()    -- a Vide source: other screens step aside while it is true

	This module holds the state (which shelf, which page, what is picked, what you are
	wearing); OutfitsScreen draws it; Shelf asks the catalogue; the server's Outfits
	script does the dressing and offers the sale.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Vide = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Vide"))
local shared = ReplicatedStorage:WaitForChild("Threes")
local OutfitList = require(shared:WaitForChild("OutfitList"))

local OutfitsScreen = require(script.OutfitsScreen)
local Sfx = require(script.Parent.Ui.Sfx)
local Shelf = require(script.Shelf)

local source = Vide.source

type Item = Shelf.Item

local OutfitRemote = shared:WaitForChild("Remotes"):WaitForChild("Outfit") :: RemoteEvent

local PER_PAGE = 8
local WORN_ATTRIBUTE = "OutfitWorn"
local RENDER_STEP = "ThreesOutfits"
local CAMERA_BACK = 11 -- studs in front of you the camera stands
local CAMERA_SIDE = 3.4 -- and to one side, so you stand left of the panel
local CAMERA_RATE = 6
local FIELD_OF_VIEW = 50

local Outfits = {}

local player = Players.LocalPlayer
local isOpen = source(false)
local shelf = source(OutfitList.categories[1].key)
local page = source(1)
local known = source({} :: { Item }) -- everything fetched from this shelf so far
local more = source(false) -- the catalogue may have more of this shelf
local loading = source(false)
local selected = source(nil :: Item?)
local worn = source({} :: { [number]: boolean })
local owned = source({} :: { [number]: boolean })
local askedOwned: { [number]: boolean } = {} -- ids the server has already been asked about
local MOST_WORDS = 50 -- letters of a search that are sent to the catalogue
local mounted = false
local asked = 0 -- changes with every fetch, so a slow answer for an old shelf is dropped

local function readWorn()
	local now: { [number]: boolean } = {}
	local listed = player:GetAttribute(WORN_ATTRIBUTE)
	if typeof(listed) == "string" then
		for id in string.gmatch(listed, "%d+") do
			local number = tonumber(id)
			if number then
				now[number] = true
			end
		end
	end
	worn(now)
end

local function pageItems(): { Item }
	local items: { Item } = {}
	local all = known()
	local first = (page() - 1) * PER_PAGE
	for i = first + 1, math.min(first + PER_PAGE, #all) do
		table.insert(items, all[i])
	end
	return items
end

-- Fetches enough of the current shelf to show page `wanted`, then shows it.
local function show(wanted: number)
	asked += 1
	local mine = asked
	local key = shelf()
	loading(true)
	task.spawn(function()
		local items = Shelf.load(key, wanted * PER_PAGE + 1)
		if asked ~= mine then
			return
		end
		known(table.clone(items))
		more(Shelf.hasMore(key))
		local last = math.max(1, math.ceil(#items / PER_PAGE))
		page(math.min(wanted, last))
		loading(false)
		-- find out which of the items now on show are already yours
		local ask: { number } = {}
		for _, item in ipairs(pageItems()) do
			if not askedOwned[item.id] then
				askedOwned[item.id] = true
				table.insert(ask, item.id)
			end
		end
		if #ask > 0 then
			OutfitRemote:FireServer("owned", ask)
		end
	end)
end

local function hasNext(): boolean
	return #known() > page() * PER_PAGE or more()
end

-- The camera stands in front of you while the shop is open, a little to one side.
local function watchYou(dt: number)
	local camera = workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not camera or not root or not root:IsA("BasePart") then
		return
	end
	local facing = root.CFrame
	local from = (facing * CFrame.new(-CAMERA_SIDE, 1.2, -CAMERA_BACK)).Position
	local at = (facing * CFrame.new(-CAMERA_SIDE, 0.6, 0)).Position
	camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(from, at), 1 - math.exp(-CAMERA_RATE * dt))
end

local ownType: Enum.CameraType? = nil
local ownView: number? = nil

local function takeCamera()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	ownType, ownView = camera.CameraType, camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FIELD_OF_VIEW
	RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 2, watchYou)
end

local function giveCameraBack()
	RunService:UnbindFromRenderStep(RENDER_STEP)
	local camera = workspace.CurrentCamera
	if camera and ownType then
		camera.CameraType = ownType
		camera.FieldOfView = ownView or camera.FieldOfView
	end
	ownType, ownView = nil, nil
end

local function mount()
	if mounted then
		return
	end
	mounted = true
	player:GetAttributeChangedSignal(WORN_ATTRIBUTE):Connect(readWorn)
	readWorn()
	OutfitRemote.OnClientEvent:Connect(function(what: unknown, ids: unknown)
		if what == "owned" and typeof(ids) == "table" then
			local now = table.clone(owned())
			for _, id in ipairs(ids :: { unknown }) do
				if typeof(id) == "number" then
					now[id] = true
				end
			end
			owned(now)
		end
	end)
	-- sitting down at a card table shuts the shop: the table needs the camera
	player:GetAttributeChangedSignal("AtTable"):Connect(function()
		if player:GetAttribute("AtTable") then
			Outfits.close()
		end
	end)
	Vide.mount(function()
		return OutfitsScreen({
			open = isOpen,
			shelf = shelf,
			items = pageItems,
			page = page,
			hasNext = hasNext,
			loading = loading,
			selected = selected,
			worn = worn,
			owned = owned,
			onSearch = function(words: string)
				local trimmed = string.sub((string.gsub(words, "^%s*(.-)%s*$", "%1")), 1, MOST_WORDS)
				if trimmed ~= "" then
					Sfx.play("tab")
					shelf(Shelf.searchKey(trimmed))
					selected(nil)
					known({})
					page(1)
					show(1)
				end
			end,
			onShelf = function(key: string)
				if key ~= shelf() then
					Sfx.play("tab")
					shelf(key)
					selected(nil)
					known({})
					page(1)
					show(1)
				end
			end,
			onPick = function(item: Item)
				selected(item)
			end,
			onPage = function(step: number)
				show(math.max(1, page() + step))
			end,
			onTry = function()
				local item = selected()
				if item then
					OutfitRemote:FireServer(if worn()[item.id] then "off" else "try", item.id)
				end
			end,
			onBuy = function()
				local item = selected()
				if item then
					OutfitRemote:FireServer("buy", item.id)
				end
			end,
			onReset = function()
				OutfitRemote:FireServer("reset")
			end,
			onClose = Outfits.close,
		})
	end, player:WaitForChild("PlayerGui"))
end

Outfits.isOpen = isOpen

function Outfits.open()
	if isOpen() then
		return
	end
	mount()
	isOpen(true)
	takeCamera()
	if #known() == 0 then
		show(1)
	end
end

function Outfits.close()
	if not isOpen() then
		return
	end
	isOpen(false)
	giveCameraBack()
end

return Outfits

-- The game's sound: the engine and storm loops, and the one-shot effects.
-- In Studio this lives at ReplicatedStorage.RescueFlight.Client.Sounds.

local Ui = require(script.Parent.Ui)
local new = Ui.new

local Sounds = {}

-- `world` is the folder the players and their wiring are kept in.
function Sounds.new(Config, world)
	local sounds = {}
	-- Sound. Asset ids live in Config.Sounds; an empty id leaves that sound out.
	local audioOut = new("AudioDeviceOutput", { Name = "FlightAudioOut" }, world)
	local function loopingSound(name, asset)
		if not asset or asset == "" then
			return nil
		end
		local audio = new("AudioPlayer", { Name = name, Asset = asset, Looping = true, Volume = 0 }, world)
		new("Wire", { SourceInstance = audio, TargetInstance = audioOut }, audio)
		audio:Play()
		return audio
	end
	local engineSound = loopingSound("Engine", Config.Sounds.Engine)
	local stormSound = loopingSound("StormWind", Config.Sounds.Storm)

	-- One-shot effects, by their name in Config.Sounds. Each has one player, made at the
	-- start so it has loaded by the time it is wanted; playing it again starts it over.
	local effects = {}
	for name, asset in Config.Sounds do
		if name ~= "Engine" and name ~= "Storm" and asset ~= "" then
			local audio = new("AudioPlayer", { Name = name, Asset = asset, Volume = 0.5 }, world)
			new("Wire", { SourceInstance = audio, TargetInstance = audioOut }, audio)
			effects[name] = audio
		end
	end
	function sounds.play(name, volume, speed)
		local audio = effects[name]
		if not audio then
			return
		end
		audio.Volume = volume or 0.5
		audio.PlaybackSpeed = speed or 1
		audio.TimePosition = 0
		audio:Play()
	end

	-- The engine follows the plane's speed; the wind rises in a storm and in a glide.
	function sounds.update(dt, state)
		local blend = math.min(1, 3 * dt)
		if engineSound then
			local volume = if state.mode == "gliding" then 0 elseif state.mode == "parked" then 0.15 else 0.4
			engineSound.Volume += (volume - engineSound.Volume) * blend
			engineSound.PlaybackSpeed = 0.7 + 0.5 * state.speed / Config.CruiseSpeed
		end
		if stormSound then
			local volume = if state.inStorm then 0.6 elseif state.mode == "gliding" then 0.25 else 0
			stormSound.Volume += (volume - stormSound.Volume) * blend
		end
	end
	return sounds
end

return Sounds

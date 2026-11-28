--!strict

const PlayersService = game:GetService("Players")

const Hamper = require("../Hamper")
const Promise = require("../Promise")
const Instances = require("./Instances")

const charkey = {}

const Players = {}

function Players.OnPlayer(callback: (player: Player, hamper: Hamper.Hamper) -> ()): Hamper.Hamper
	const root = Hamper.New()

	const function track(player: Player)
		const scope = root:Extend(player)
		--print(player.Name)
		task.spawn(callback, player, scope)
	end

	root:Connect(PlayersService.PlayerAdded, track)

	root:Connect(PlayersService.PlayerRemoving, function(player: Player)
		root:Remove(player)
	end)

	for _, player in PlayersService:GetPlayers() do
		track(player)
	end

	return root
end

function Players.OnCharacter(
	player: Player,
	callback: (character: Model, hamper: Hamper.Hamper) -> ()
): Hamper.Hamper
	const root = Hamper.New()

	const function track(character: Model)
		const scope = root:Extend(charkey)
		task.spawn(callback, character, scope)
	end

	root:Connect(player.CharacterAdded, track)

	root:Connect(player.CharacterRemoving, function()
		root:Remove(charkey)
	end)

	if player.Character then
		track(player.Character)
	end

	return root
end

function Players.OnPlayerCharacter(
	callback: (player: Player, character: Model, hamper: Hamper.Hamper) -> ()
): Hamper.Hamper
	return Players.OnPlayer(function(player, scope)
		scope:Add(Players.OnCharacter(player, function(character, characterScope)
			callback(player, character, characterScope)
		end))
	end)
end

function Players.WaitForCharacter(player: Player): Promise.Promise
	if player.Character then
		return Promise.Resolve(player.Character)
	end

	const left = Promise.FromEvent(PlayersService.PlayerRemoving, function(removed: Player)
		return removed == player
	end)

	return Promise.Race({
		Promise.FromEvent(player.CharacterAdded),
		left:Then(function()
			return Promise.Reject("Player left")
		end),
	})
end

function Players.WaitForHumanoid(player: Player, timeout: number?): Promise.Promise
	return Players.WaitForCharacter(player):Then(function(character: Model)
		return Instances.WaitForChild(character, "Humanoid", timeout)
	end)
end

return Players

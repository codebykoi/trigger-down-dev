local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AdminRegistry = require(ReplicatedStorage.Shared.Configs.Registries.Admin)

return function(context)
	local executor = context.Executor
	if context.Group == "Admin" and (executor == nil or not AdminRegistry:IsAdmin(executor.UserId)) then
		return "You do not have permission to run this command."
	end

	return nil
end

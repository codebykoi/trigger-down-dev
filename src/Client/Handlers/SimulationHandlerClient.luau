local SimulationHandlerClient = {
	dependencies = { "PhysicsHandlerClient" },
}

function SimulationHandlerClient.OnInit(_self: SimulationHandlerClient) end

function SimulationHandlerClient.OnStart(_self: SimulationHandlerClient) end

export type SimulationHandlerClient = typeof(SimulationHandlerClient)
return SimulationHandlerClient :: SimulationHandlerClient

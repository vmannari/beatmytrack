"""Leases held through endpoint validation and response serialization."""


class RequestLeases:
    def __init__(self, boundary, scope):
        self.boundary, self.scope = boundary, scope
        self.acquired = False
        self.acquired_pool = None
        self.discovery_receiving = False
        self.discovery_network_receive_key = None
        self.discovery_receive_key = None
        self.control_receive_key = None

    def release(self):
        self.boundary.release_control_receiver(self.control_receive_key)
        # Include Pydantic validation, the endpoint, storage and response
        # serialization: releasing after json.loads did not bound live trees.
        self.scope.get("state", {}).pop("bounded_json", None)
        if self.scope.get("state", {}).pop("discovery_query_admitted", False):
            self.boundary.discovery_queries.release()
        if self.acquired:
            self.acquired_pool.release()
        if self.discovery_receiving:
            self.boundary.discovery_receivers.release()
            self.boundary.discovery_receiving_keys.discard(self.discovery_receive_key)
            self.boundary.release_anonymous_receiver(self.discovery_network_receive_key)
        if self.scope.get("state", {}).pop("discovery_search_admitted", False):
            self.boundary.discovery_expensive.release()

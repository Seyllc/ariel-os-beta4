"""Conversation-scoped consumer of the ordinary F4 call tool."""
import json


class ProfileConversation:
    """Bind one instance to one authenticated F4 transport and conversation."""

    def __init__(self, call, conversation_ref):
        self.call = call
        self.conversation_ref = conversation_ref
        self.cache = {}
        self.last_trigger = None

    def query(self, route_domain, purpose, audience, selector, **cuts):
        return dict(conversation_ref=self.conversation_ref, route_domain=route_domain,
                    purpose=purpose, audience=audience, selector=selector, **cuts)

    def on_context(self, query, *, relevant, identity_resolved=True):
        if not relevant or not identity_resolved or not query.get("selector"):
            self.last_trigger = None
            return None
        key = json.dumps(query, sort_keys=True)
        if self.last_trigger == key:
            return None
        signal = self.call("profile.recognize", {"query": query})
        self.last_trigger = key
        return signal["available"]

    def page(self, query, layer, *, cursor=None):
        key = (json.dumps(query, sort_keys=True), layer, cursor)
        args = dict(query=query, layer=layer)
        cached = self.cache.get(key)
        if cached:
            checked = self.call("profile.retrieve", dict(args, revalidate=cached["query_ref"]))
            if checked.get("status") == "NOT_MODIFIED":
                return json.loads(json.dumps(cached))
            del self.cache[key]
        if cursor:
            args["cursor"] = cursor
        page = self.call("profile.retrieve", args)
        if page.get("query_ref"):
            self.cache[key] = json.loads(json.dumps(page))
        return page

    def report(self, query, page, impact, submission_ref):
        if impact == "FORM":
            return None
        return self.call("profile.record_material_use", dict(
            query=query, query_ref=page["query_ref"], submission_ref=submission_ref,
            selection=[item["ref"] for item in page["items"]], impact=impact))

    @staticmethod
    def continue_with(page, *, could_change_answer, remaining_pages):
        if not could_change_answer or remaining_pages <= 0:
            return None
        return page.get("cursor") if page.get("has_more") else None

    def response_context(self, query, *, impact, current_preference=None):
        """Return context for composition after a fresh server check."""
        if query["audience"] != "OWNER_INTERNAL":
            return {}
        if impact == "FORM":
            if current_preference is not None:
                return {"guidance": [current_preference]}
            page = self.page(query, 1)
            return {"guidance": [item["guidance"] for item in page["items"] if not item["review"]]}
        page = self.page(query, 2)
        return {"query_ref": page.get("query_ref"), "basis_for_owner": [
            {key: item.get(key) for key in ("ref", "kind", "statement", "attribution", "precision", "perspective_start",
                                        "perspective_end", "recorded_at", "evidence", "review", "limitations")}
            for item in page["items"]
        ]}

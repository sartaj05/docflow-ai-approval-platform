class APIVersionMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        response = self.get_response(request)
        if request.path.startswith("/api/v2/"):
            response["X-DocFlow-API-Version"] = "v2"
        elif request.path.startswith("/api/v1/"):
            response["X-DocFlow-API-Version"] = "v1"
            response["Deprecation"] = "true"
        return response

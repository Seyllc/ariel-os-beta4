"""Direct local settings client. Use an operator-verified project URL and publishable key."""
import argparse
import getpass
import json
import sys
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, ProxyHandler, Request, build_opener


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def post(url, fields, public_key, token=None):
    endpoint = urlsplit(url)
    if endpoint.username or endpoint.password or not (
        endpoint.scheme == "https" or
        (endpoint.scheme == "http" and endpoint.hostname in ("127.0.0.1", "::1"))
    ):
        raise ValueError("Use HTTPS or local loopback")
    headers = {"Content-Type": "application/json", "apikey": public_key}
    if token:
        headers["Authorization"] = "Bearer " + token
    request = Request(url, data=b"" if fields is None else json.dumps(fields).encode(), headers=headers)
    with build_opener(ProxyHandler({}), NoRedirect()).open(request, timeout=15) as response:
        data = response.read()
        return json.loads(data) if data else None


def submit(rest_base, public_key, token, request):
    return post(rest_base + "/rpc/ariel_os_connector", {"p_owner_request": request}, public_key, token)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project_url")
    parser.add_argument("request_file", type=Path)
    args = parser.parse_args()
    base = args.project_url.rstrip("/")
    public_key = input("Project publishable key: ").strip()
    if not public_key.startswith("sb_publishable_"):
        parser.error("A project publishable key is required")
    loaded = json.loads(args.request_file.read_text(encoding="utf8"))
    # One request object, or a list of them sent in order under one session.
    # Re-running the same file is safe: each submission_ref replays as DUPLICATE.
    requests = loaded if isinstance(loaded, list) else [loaded]
    auth = base + "/auth/v1"
    session = post(auth + "/token?grant_type=password", {
        "email": input("Owner email: "), "password": getpass.getpass()
    }, public_key)
    token = session["access_token"]
    done = 0
    try:
        for request in requests:
            try:
                receipt = submit(base + "/rest/v1", public_key, token, request)
            except HTTPError as error:
                sys.exit(f"Owner request {done + 1} of {len(requests)} failed "
                         f"(HTTP {error.code}, {request.get('submission_ref')}); {done} sent before it")
            print(json.dumps(receipt))
            done += 1
        print(f"{done} of {len(requests)} owner requests sent")
    finally:
        post(auth + "/logout?scope=local", None, public_key, token)


if __name__ == "__main__":
    try:
        main()
    except HTTPError as error:
        sys.exit(f"Owner request failed (HTTP {error.code})")

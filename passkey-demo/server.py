#!/usr/bin/env python3
"""A minimal WebAuthn relying party for trying passkeys at http://localhost:<port>/"""
import argparse
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from webauthn import (
    generate_authentication_options,
    generate_registration_options,
    options_to_json,
    verify_authentication_response,
    verify_registration_response,
)
from webauthn.helpers import base64url_to_bytes, bytes_to_base64url
from webauthn.helpers.exceptions import InvalidAuthenticationResponse, InvalidRegistrationResponse
from webauthn.helpers.structs import (
    AuthenticatorSelectionCriteria,
    PublicKeyCredentialDescriptor,
    ResidentKeyRequirement,
)

RP_ID = 'localhost'
HERE = os.path.dirname(os.path.abspath(__file__))


class Users:
    """Users and their credentials, kept in a JSON file so that they survive restarts"""

    def __init__(self, path):
        self.path = path
        self.users = {}
        if os.path.exists(path):
            with open(path) as f:
                self.users = json.load(f)

    def save(self):
        os.makedirs(os.path.dirname(self.path), exist_ok=True)
        with open(self.path, 'w') as f:
            json.dump(self.users, f, indent=1)


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != '/':
            self.send_error(404)
            return
        with open(os.path.join(HERE, 'index.html'), 'rb') as f:
            body = f.read()
        self.send_response(200)
        self.send_header('Content-Type', 'text/html; charset=utf-8')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        routes = {
            '/register/options': self.register_options,
            '/register/verify': self.register_verify,
            '/login/options': self.login_options,
            '/login/verify': self.login_verify,
        }
        if self.path not in routes:
            self.send_error(404)
            return
        request = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        try:
            status, response = routes[self.path](request)
        except (InvalidRegistrationResponse, InvalidAuthenticationResponse) as e:
            status, response = 400, {'error': str(e)}
        body = json.dumps(response).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def register_options(self, request):
        username = request['username']
        user = self.server.users.users.setdefault(username, {'credentials': []})
        options = generate_registration_options(
            rp_id=RP_ID,
            rp_name='jupyter-with-jenkins passkey demo',
            user_name=username,
            user_id=base64url_to_bytes(user['id']) if 'id' in user else None,
            authenticator_selection=AuthenticatorSelectionCriteria(resident_key=ResidentKeyRequirement.PREFERRED),
            exclude_credentials=[PublicKeyCredentialDescriptor(id=base64url_to_bytes(c['id']))
                                 for c in user['credentials']],
        )
        user['id'] = bytes_to_base64url(options.user.id)
        self.server.challenges[username] = options.challenge
        return 200, json.loads(options_to_json(options))

    def register_verify(self, request):
        username = request['username']
        verified = verify_registration_response(
            credential=request['credential'],
            expected_challenge=self.server.challenges.pop(username),
            expected_rp_id=RP_ID,
            expected_origin=self.server.origin,
        )
        self.server.users.users[username]['credentials'].append({
            'id': bytes_to_base64url(verified.credential_id),
            'public_key': bytes_to_base64url(verified.credential_public_key),
            'sign_count': verified.sign_count,
        })
        self.server.users.save()
        return 200, {'registered': username}

    def login_options(self, request):
        username = request['username']
        if username not in self.server.users.users:
            return 404, {'error': f'Unknown user: {username}'}
        options = generate_authentication_options(
            rp_id=RP_ID,
            allow_credentials=[PublicKeyCredentialDescriptor(id=base64url_to_bytes(c['id']))
                               for c in self.server.users.users[username]['credentials']],
        )
        self.server.challenges[username] = options.challenge
        return 200, json.loads(options_to_json(options))

    def login_verify(self, request):
        username = request['username']
        credential = [c for c in self.server.users.users[username]['credentials']
                      if c['id'] == request['credential']['id']][0]
        verified = verify_authentication_response(
            credential=request['credential'],
            expected_challenge=self.server.challenges.pop(username),
            expected_rp_id=RP_ID,
            expected_origin=self.server.origin,
            credential_public_key=base64url_to_bytes(credential['public_key']),
            credential_current_sign_count=credential['sign_count'],
        )
        credential['sign_count'] = verified.new_sign_count
        self.server.users.save()
        return 200, {'logged_in': username, 'sign_count': verified.new_sign_count}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--port', type=int, required=True)
    parser.add_argument('--data', required=True, help='JSON file to keep users and their credentials')
    args = parser.parse_args()

    server = ThreadingHTTPServer(('127.0.0.1', args.port), Handler)
    server.origin = f'http://localhost:{args.port}'
    server.users = Users(args.data)
    server.challenges = {}
    server.serve_forever()


if __name__ == '__main__':
    main()

"""CONNECT-only egress gateway. Never terminates TLS or logs payloads/credentials."""
import ipaddress
import select
import socket
import socketserver

ALLOWED_HOSTS = frozenset({'oauth2.googleapis.com', 'fcm.googleapis.com'})

def target(value):
    host, separator, port = value.lower().rpartition(':')
    if separator != ':' or host not in ALLOWED_HOSTS or port != '443':
        raise ValueError('Destination forbidden')
    return host

def connect(host):
    errors = []
    for _, _, _, _, address in socket.getaddrinfo(host, 443, socket.AF_INET, socket.SOCK_STREAM):
        if not ipaddress.ip_address(address[0]).is_global:
            continue
        try:
            return socket.create_connection(address, timeout=15)
        except OSError as exc:
            errors.append(exc)
    raise OSError('No permitted upstream address')

class Handler(socketserver.BaseRequestHandler):
    def handle(self):
        self.request.settimeout(15)
        data = b''
        try:
            while b'\r\n\r\n' not in data:
                chunk = self.request.recv(1024)
                if not chunk or len(data) + len(chunk) > 8192:
                    return
                data += chunk
            header, rest = data.split(b'\r\n\r\n', 1)
            method, endpoint, protocol = header.split(b'\r\n', 1)[0].decode('ascii').split()
            if method != 'CONNECT' or protocol not in ('HTTP/1.1', 'HTTP/1.0'):
                raise ValueError('CONNECT required')
            host = target(endpoint)
            with connect(host) as upstream:
                self.request.sendall(b'HTTP/1.1 200 Connection Established\r\n\r\n')
                if rest:
                    upstream.sendall(rest)
                sockets = [self.request, upstream]
                while True:
                    readable, _, _ = select.select(sockets, [], [], 90)
                    if not readable:
                        return
                    for source in readable:
                        payload = source.recv(65536)
                        if not payload:
                            return
                        (upstream if source is self.request else self.request).sendall(payload)
        except ValueError:
            self.request.sendall(b'HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n')
        except (OSError, UnicodeError):
            return

class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True
    request_queue_size = 32

if __name__ == '__main__':
    with Server(('0.0.0.0', 3128), Handler) as server:
        server.serve_forever()

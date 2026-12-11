import unittest
from unittest.mock import patch
import socket
import threading
import proxy
from proxy import target

class DestinationPolicyTest(unittest.TestCase):
    def test_only_oauth_and_fcm_over_tls(self):
        for host in ('oauth2.googleapis.com','fcm.googleapis.com'):
            self.assertEqual(host,target(host+':443'))
    def test_private_targets_redirects_and_other_domains_rejected(self):
        for value in ('localhost:443','127.0.0.1:443','169.254.169.254:443','fcm.googleapis.com.evil.test:443','evil.test:443','fcm.googleapis.com:80','fcm.googleapis.com:444','user@fcm.googleapis.com:443','fcm.googleapis.com.:443'):
            with self.subTest(value=value), self.assertRaises(ValueError): target(value)

class ProxyTransportTest(unittest.TestCase):
    def setUp(self):
        self.server=proxy.Server(('127.0.0.1',0),proxy.Handler)
        self.thread=threading.Thread(target=self.server.serve_forever,daemon=True);self.thread.start()
    def tearDown(self):
        self.server.shutdown();self.server.server_close();self.thread.join()
    def test_other_domains_and_plain_http_never_open_upstream(self):
        with patch('proxy.connect') as upstream:
            for request in (b'CONNECT example.com:443 HTTP/1.1\r\n\r\n',b'GET https://fcm.googleapis.com HTTP/1.1\r\n\r\n'):
                with socket.create_connection(self.server.server_address) as client:
                    client.sendall(request);self.assertIn(b'403 Forbidden',client.recv(512))
            upstream.assert_not_called()
    def test_allowed_tunnel_forwards_payload_without_inspection(self):
        first,second=socket.socketpair()
        def echo():
            with second:
                payload=second.recv(1024);second.sendall(payload)
        threading.Thread(target=echo,daemon=True).start()
        with patch('proxy.connect',return_value=first),socket.create_connection(self.server.server_address) as client:
            client.sendall(b'CONNECT fcm.googleapis.com:443 HTTP/1.1\r\n\r\n')
            self.assertIn(b'200 Connection Established',client.recv(1024))
            payload=b'opaque-tls-payload';client.sendall(payload);self.assertEqual(payload,client.recv(1024))
    def test_dns_rebinding_to_private_ip_is_rejected(self):
        with patch('proxy.socket.getaddrinfo',return_value=[(2,1,6,'',('169.254.169.254',443))]),patch('proxy.socket.create_connection') as connect:
            with self.assertRaises(OSError):proxy.connect('oauth2.googleapis.com')
            connect.assert_not_called()

if __name__ == '__main__': unittest.main()

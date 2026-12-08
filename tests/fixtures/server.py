"""Tiny local server for the integration test: /page is HTML, /moved redirects to another host
name (localhost vs 127.0.0.1), /gone is 404, /hang never answers. Prints its port on the first line, then serves."""
import http.server
import sys


class H(http.server.BaseHTTPRequestHandler):
    daemon_threads = True

    def log_message(self, *a):
        pass

    def do_GET(self):
        port = self.server.server_address[1]
        if self.path == "/page":
            body = b"<html><body><main><h2>Local page</h2><p>served for the test</p></main></body></html>"
            self.send_response(200)
            self.send_header("content-type", "text/html")
            self.send_header("content-length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        elif self.path == "/hang":
            # accepts and never answers: the converter would wait for ever
            import time

            time.sleep(120)
        elif self.path == "/moved":
            self.send_response(302)
            self.send_header("location", f"http://localhost:{port}/page")
            self.send_header("content-length", "0")
            self.end_headers()
        else:
            self.send_response(404)
            self.send_header("content-length", "0")
            self.end_headers()


srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
print(srv.server_address[1], flush=True)
srv.serve_forever()

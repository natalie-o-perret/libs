#!/usr/bin/env python3
"""Terminate or originate verified TLS for the loopback-only Roc apps."""

import argparse
import asyncio
import ssl
import sys
from contextlib import suppress

LOCAL = "127.0.0.1"


def options():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(dest="mode", required=True)
    listen = modes.add_parser("listen", help="TLS listener for a local server or bouncer")
    listen.add_argument("port", type=int)
    listen.add_argument("local_port", type=int)
    listen.add_argument("--bind", default=LOCAL)
    listen.add_argument("--cert", required=True)
    listen.add_argument("--key", required=True)
    listen.add_argument("--client-ca", help="require a client certificate from this CA")

    connect = modes.add_parser("connect", help="local endpoint for a TLS upstream")
    connect.add_argument("port", type=int)
    connect.add_argument("host")
    connect.add_argument("remote_port", type=int)
    connect.add_argument("--ca", help="override the system trust store")
    connect.add_argument("--cert")
    connect.add_argument("--key")
    args = parser.parse_args()
    if bool(args.cert) != bool(args.key):
        parser.error("provide both --cert and --key")
    return args


def tls(args):
    if args.mode == "listen":
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        if args.client_ca:
            context.load_verify_locations(cafile=args.client_ca)
            context.verify_mode = ssl.CERT_REQUIRED
    else:
        context = ssl.create_default_context(cafile=args.ca)
    context.minimum_version = ssl.TLSVersion.TLSv1_2
    if args.cert:
        context.load_cert_chain(args.cert, args.key)
    return context


async def copy(reader, writer):
    while data := await reader.read(16384):
        writer.write(data)
        await asyncio.wait_for(writer.drain(), 10)


async def bridge(reader, writer, host, port, upstream_tls):
    writers = [writer]
    tasks = []
    try:
        # Never pass IRC credentials until the TLS handshake has succeeded.
        options = {}
        if upstream_tls:
            options = dict(ssl=upstream_tls, server_hostname=host, ssl_shutdown_timeout=2)
        remote, upstream = await asyncio.wait_for(
            asyncio.open_connection(host, port, **options), 5
        )
        writers.append(upstream)
        tasks = [
            asyncio.create_task(copy(reader, upstream)),
            asyncio.create_task(copy(remote, writer)),
        ]
        await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
    except OSError as err:
        print(f"IRC bridge connection failed ({type(err).__name__})", file=sys.stderr)
    finally:
        for task in tasks:
            task.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)
        for stream in writers:
            stream.close()
        for stream in writers:
            with suppress(OSError):
                await stream.wait_closed()


async def serve(args):
    context = tls(args)
    if args.mode == "listen":
        bind, host, port, upstream_tls = args.bind, LOCAL, args.local_port, None
        options = dict(ssl=context, ssl_handshake_timeout=5, ssl_shutdown_timeout=2)
    else:
        bind, host, port, upstream_tls = LOCAL, args.host, args.remote_port, context
        options = {}

    async def accept(reader, writer):
        await bridge(reader, writer, host, port, upstream_tls)

    server = await asyncio.start_server(accept, bind, args.port, **options)
    async with server:
        print("LISTEN", server.sockets[0].getsockname()[1], flush=True)
        await server.serve_forever()


if __name__ == "__main__":
    try:
        asyncio.run(serve(options()))
    except KeyboardInterrupt:
        pass

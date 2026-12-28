//! TLS transport for the IRC build of basic-cli. Roc selects the endpoint.
//! Parse the configuration before opening a socket.
use crate::socket::{wait_ready, Deadline};
use rustls::pki_types::{pem::PemObject, CertificateDer, PrivateKeyDer, ServerName};
use rustls::server::WebPkiClientVerifier;
use rustls::{ClientConfig, ClientConnection, Connection, RootCertStore, ServerConfig, ServerConnection};
use socket2::Socket;
use std::io::{self, ErrorKind, Read, Write};
use std::sync::Arc;
use std::{env, path::Path};

fn invalid(error: impl std::fmt::Display) -> io::Error {
    io::Error::new(ErrorKind::InvalidInput, error.to_string())
}

fn chain(path: &Path) -> io::Result<Vec<CertificateDer<'static>>> {
    let certificates = CertificateDer::pem_file_iter(path)
        .map_err(invalid)?
        .collect::<Result<Vec<_>, _>>()
        .map_err(invalid)?;
    if certificates.is_empty() {
        return Err(invalid("empty certificate chain"));
    }
    Ok(certificates)
}

fn roots(path: &Path) -> io::Result<RootCertStore> {
    let mut store = RootCertStore::empty();
    for cert in chain(path)? {
        store.add(cert).map_err(invalid)?;
    }
    Ok(store)
}

type Identity = (Vec<CertificateDer<'static>>, PrivateKeyDer<'static>);

fn identity(prefix: &str) -> io::Result<Option<Identity>> {
    let cert = env::var_os(format!("{prefix}_CERT"));
    let key = env::var_os(format!("{prefix}_KEY"));
    match (cert, key) {
        (None, None) => Ok(None),
        (Some(cert), Some(key)) => Ok(Some((
            chain(cert.as_ref())?,
            PrivateKeyDer::from_pem_file(key).map_err(invalid)?,
        ))),
        _ => Err(invalid("both certificate and key required")),
    }
}

pub(crate) fn server() -> io::Result<Arc<ServerConfig>> {
    let (certs, key) = identity("IRC_TLS")?.ok_or_else(|| invalid("no server identity"))?;
    let config = ServerConfig::builder();
    let config = match env::var_os("IRC_CLIENT_CA") {
        Some(path) => {
            let verifier = WebPkiClientVerifier::builder(Arc::new(roots(path.as_ref())?))
                .build()
                .map_err(invalid)?;
            config.with_client_cert_verifier(verifier)
        }
        None => config.with_no_client_auth(),
    };
    Ok(Arc::new(config.with_single_cert(certs, key).map_err(invalid)?))
}

pub(crate) fn accepted(config: &Arc<ServerConfig>) -> io::Result<Connection> {
    // Defer all I/O to bounded reads so a silent peer cannot block accept.
    ServerConnection::new(config.clone())
        .map(Connection::Server)
        .map_err(invalid)
}

pub(crate) fn client(host: &str) -> io::Result<Connection> {
    let name = ServerName::try_from(host.to_owned()).map_err(invalid)?;
    let store = match env::var_os("IRC_UPSTREAM_CA_FILE") {
        Some(path) => roots(path.as_ref())?,
        None => RootCertStore::from_iter(webpki_roots::TLS_SERVER_ROOTS.iter().cloned()),
    };
    let config = ClientConfig::builder().with_root_certificates(store);
    let config = match identity("IRC_UPSTREAM")? {
        Some((certs, key)) => config.with_client_auth_cert(certs, key).map_err(invalid)?,
        None => config.with_no_client_auth(),
    };
    ClientConnection::new(Arc::new(config), name)
        .map(Connection::Client)
        .map_err(invalid)
}

// Preserve partial records across short read timeouts. Never reset a deadline
// when rustls needs more I/O or changes direction.
fn drive(tls: &mut Connection, mut socket: &Socket, deadline: Deadline) -> io::Result<()> {
    loop {
        deadline.remaining()?;
        match tls.complete_io(&mut socket) {
            Err(e) if e.kind() == ErrorKind::WouldBlock => {
                wait_ready(socket, tls.wants_write(), deadline)?;
            }
            Err(e) if e.kind() == ErrorKind::Interrupted => continue,
            result => return result.map(|_| ()),
        }
    }
}

pub(crate) fn read(
    tls: &mut Connection,
    socket: &Socket,
    bytes: &mut [u8],
    deadline: Deadline,
) -> io::Result<usize> {
    loop {
        match tls.reader().read(bytes) {
            Err(e) if e.kind() == ErrorKind::WouldBlock => drive(tls, socket, deadline)?,
            result => return result,
        }
    }
}

pub(crate) fn flush(tls: &mut Connection, socket: &Socket, deadline: Deadline) -> io::Result<()> {
    while tls.is_handshaking() || tls.wants_write() {
        drive(tls, socket, deadline)?;
    }
    Ok(())
}

pub(crate) fn write(
    tls: &mut Connection,
    socket: &Socket,
    mut bytes: &[u8],
    deadline: Deadline,
) -> io::Result<()> {
    flush(tls, socket, deadline)?;
    while !bytes.is_empty() {
        let written = tls.writer().write(bytes)?;
        if written == 0 {
            return Err(ErrorKind::WriteZero.into());
        }
        bytes = &bytes[written..];
        flush(tls, socket, deadline)?;
    }
    Ok(())
}

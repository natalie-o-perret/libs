/* Private ABI for irc.transport. Blood's linear wrappers own the handles and
 * the sockets. OpenSSL only borrows a descriptor until SSL_free. */
#include <arpa/inet.h>
#include <errno.h>
#include <stdint.h>
#include <string.h>
#include <sys/socket.h>
#include <openssl/err.h>
#include <openssl/ssl.h>
#include <openssl/x509v3.h>

#if OPENSSL_VERSION_MAJOR < 3
#error "IRC requires OpenSSL 3 or newer"
#endif

/* A nonblocking socket BIO avoids changing SIGPIPE handling for the process. */
static BIO_METHOD *socket_method;
static CRYPTO_ONCE once = CRYPTO_ONCE_STATIC_INIT;

static int socket_io(BIO *bio, void *data, int count, int writing)
{
    int fd = (int)(intptr_t)BIO_get_data(bio);
    BIO_clear_retry_flags(bio);
    ssize_t n = writing ? send(fd, data, (size_t)count, MSG_NOSIGNAL)
                        : recv(fd, data, (size_t)count, 0);
    if (n < 0 && (errno == EWOULDBLOCK || errno == EAGAIN || errno == EINTR)) {
        if (writing)
            BIO_set_retry_write(bio);
        else
            BIO_set_retry_read(bio);
    }
    return (int)n;
}

static int socket_write(BIO *bio, const char *data, int n) { return socket_io(bio, (void *)data, n, 1); }
static int socket_read(BIO *bio, char *data, int n) { return socket_io(bio, data, n, 0); }
static long socket_ctrl(BIO *bio, int command, long number, void *pointer)
{
    (void)bio;
    (void)number;
    (void)pointer;
    return command == BIO_CTRL_FLUSH;
}

static void init_socket_method(void)
{
    BIO_METHOD *method = BIO_meth_new(BIO_get_new_index() | BIO_TYPE_SOURCE_SINK, "IRC socket");
    if (method && BIO_meth_set_write(method, socket_write) &&
        BIO_meth_set_read(method, socket_read) && BIO_meth_set_ctrl(method, socket_ctrl))
        socket_method = method;
    else
        BIO_meth_free(method);
}

static SSL *stream(SSL_CTX *ctx, int fd)
{
    if (!CRYPTO_THREAD_run_once(&once, init_socket_method) || !socket_method)
        return NULL;
    SSL *ssl = SSL_new(ctx);
    if (!ssl)
        return NULL;
    BIO *bio = BIO_new(socket_method);
    if (!bio) {
        SSL_free(ssl);
        return NULL;
    }
    BIO_set_data(bio, (void *)(intptr_t)fd);
    BIO_set_init(bio, 1);
    SSL_set_bio(ssl, bio, bio);
    return ssl;
}

static int no_prompt(char *output, int size, int writing, void *userdata)
{
    (void)output;
    (void)size;
    (void)writing;
    (void)userdata;
    return 0;
}

static int copy_text(char *out, size_t capacity, const uint8_t *input, size_t n)
{
    if (n >= capacity || (n && (!input || memchr(input, 0, n))))
        return 0;
    if (n)
        memcpy(out, input, n);
    out[n] = 0;
    return 1;
}

static SSL_CTX *context(int server, const uint8_t *cert, size_t cert_len,
                        const uint8_t *key, size_t key_len, const uint8_t *ca, size_t ca_len)
{
    ERR_clear_error();
    char cert_path[4096], key_path[4096], ca_path[4096];
    if ((server && !cert_len) || (!!cert_len != !!key_len) ||
        !copy_text(cert_path, sizeof(cert_path), cert, cert_len) ||
        !copy_text(key_path, sizeof(key_path), key, key_len) ||
        !copy_text(ca_path, sizeof(ca_path), ca, ca_len))
        return NULL;
    SSL_CTX *ctx = SSL_CTX_new(server ? TLS_server_method() : TLS_client_method());
    if (!ctx)
        return NULL;
    if (!SSL_CTX_set_min_proto_version(ctx, TLS1_2_VERSION))
        goto fail;
    SSL_CTX_set_options(ctx, SSL_OP_NO_RENEGOTIATION | SSL_OP_NO_COMPRESSION);
    SSL_CTX_set_mode(ctx, SSL_MODE_ENABLE_PARTIAL_WRITE | SSL_MODE_ACCEPT_MOVING_WRITE_BUFFER);
    SSL_CTX_set_default_passwd_cb(ctx, no_prompt);
    if (cert_len && (!SSL_CTX_use_certificate_chain_file(ctx, cert_path) ||
                     !SSL_CTX_use_PrivateKey_file(ctx, key_path, SSL_FILETYPE_PEM) ||
                     !SSL_CTX_check_private_key(ctx)))
        goto fail;
    if (ca_len || !server) {
        int ok = ca_len ? SSL_CTX_load_verify_file(ctx, ca_path) : SSL_CTX_set_default_verify_paths(ctx);
        if (!ok)
            goto fail;
        SSL_CTX_set_verify(ctx, SSL_VERIFY_PEER | (server ? SSL_VERIFY_FAIL_IF_NO_PEER_CERT : 0), NULL);
    }
    return ctx;
fail:
    SSL_CTX_free(ctx);
    return NULL;
}

uint64_t blood_irc_tls_server(const uint8_t *cert, size_t cert_len, const uint8_t *key,
                              size_t key_len, const uint8_t *ca, size_t ca_len)
{
    return (uintptr_t)context(1, cert, cert_len, key, key_len, ca, ca_len);
}

void blood_irc_tls_server_free(uint64_t handle)
{
    SSL_CTX_free((SSL_CTX *)(uintptr_t)handle);
}

uint64_t blood_irc_tls_accept(uint64_t server, int32_t fd)
{
    SSL *ssl = stream((SSL_CTX *)(uintptr_t)server, fd);
    if (ssl)
        SSL_set_accept_state(ssl);
    return (uintptr_t)ssl;
}

uint64_t blood_irc_tls_connect(int32_t fd, const uint8_t *name, size_t name_len,
                              const uint8_t *ca, size_t ca_len, const uint8_t *cert,
                              size_t cert_len, const uint8_t *key, size_t key_len, int64_t now)
{
    char host[254];
    if (!name_len || !copy_text(host, sizeof(host), name, name_len))
        return 0;
    SSL_CTX *ctx = context(0, cert, cert_len, key, key_len, ca, ca_len);
    if (!ctx)
        return 0;
    SSL *ssl = stream(ctx, fd);
    SSL_CTX_free(ctx);
    if (!ssl)
        return 0;
    X509_VERIFY_PARAM *params = SSL_get0_param(ssl);
    X509_VERIFY_PARAM_set_time(params, (time_t)now);
    X509_VERIFY_PARAM_set_hostflags(params, X509_CHECK_FLAG_NO_PARTIAL_WILDCARDS |
                                          X509_CHECK_FLAG_NEVER_CHECK_SUBJECT);
    unsigned char address[16];
    if (inet_pton(AF_INET, host, address) || inet_pton(AF_INET6, host, address)) {
        if (!X509_VERIFY_PARAM_set1_ip_asc(params, host))
            goto fail;
    } else {
        if (!SSL_set_tlsext_host_name(ssl, host) || !SSL_set1_host(ssl, host))
            goto fail;
    }
    SSL_set_connect_state(ssl);
    return (uintptr_t)ssl;
fail:
    SSL_free(ssl);
    return 0;
}

/* Positive means progress, zero means retry, -2 is a verified close_notify.
 * An unauthenticated EOF or a malformed TLS record is always a hard failure. */
static int32_t status(SSL *ssl, int result)
{
    if (result > 0)
        return result;
    switch (SSL_get_error(ssl, result)) {
    case SSL_ERROR_WANT_READ:
    case SSL_ERROR_WANT_WRITE:
        return 0;
    case SSL_ERROR_ZERO_RETURN:
        return -2;
    default:
        return -1;
    }
}

int32_t blood_irc_tls_handshake(uint64_t handle)
{
    SSL *ssl = (SSL *)(uintptr_t)handle;
    ERR_clear_error();
    return status(ssl, SSL_do_handshake(ssl));
}

int32_t blood_irc_tls_write(uint64_t handle, const uint8_t *data, size_t n)
{
    SSL *ssl = (SSL *)(uintptr_t)handle;
    ERR_clear_error();
    return n && n <= 65536 ? status(ssl, SSL_write(ssl, data, (int)n)) : -1;
}

int32_t blood_irc_tls_read(uint64_t handle, uint8_t *data, size_t n)
{
    SSL *ssl = (SSL *)(uintptr_t)handle;
    ERR_clear_error();
    return n && n <= 65536 ? status(ssl, SSL_read(ssl, data, (int)n)) : -1;
}

void blood_irc_tls_close(uint64_t handle, int32_t notify)
{
    SSL *ssl = (SSL *)(uintptr_t)handle;
    if (notify)
        (void)SSL_shutdown(ssl);
    SSL_free(ssl);
}

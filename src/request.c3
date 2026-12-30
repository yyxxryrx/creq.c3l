module creq;
import std;
import curl;

struct Request
{
    Client* client;
    Curl* easy;
}

module creq::req;
import curl;
import creq::resp;

<*
 @param [&in] p
 @param [&inout] ud
*>
fn usz header_cb(char* p, usz size, usz n, void* ud) @private
{
    Conn* c     = ud;
    String line = (String)p[:n];
    log::debug("line: %s", line);
    c.headers.append(line);
    if (line == "\r\n" || line == "\n")
    {
        CLong code;
        curl::easy_getinfo(c.easy, RESPONSE_CODE, &code);
        if (code >= 200) c.headers_done = true;
        c.code = (long)code;
    }
    return size * n;
}


fn sz write_cb(char* p, sz, sz n, void* ud) @private
{
    Conn* c = ud;
    if (!c.want_body)
    {
        c.paused = true;
		c.status = PAUSED;
        return creq::CURL_WRITEFUNC_PAUSE;
    }

    if (c.stream)
    {
        sz? len = c.stream.write(p[:n]);
        if (try len) c.recv_size += len;
        return len ?? creq::CURL_WRITEFUNC_ERROR;
    }

    c.body_buf.push_all(p[:n]);
    c.recv_size += n;
    if (c.chunk_size > 0 && c.body_buf.len() >= c.chunk_size) c.ensure_paused();
    return n;
}

fn Request new(Client* client, String url)
{
    Request req;
    req.init(client, url);
    return req;
}

fn Request* Request.init(&self, Client* client, String url)
{
    self.client = client;
    self.easy = curl::easy_init();
    curl::easy_setopt(self.easy, URL, url);
    curl::easy_setopt(self.easy, WRITEFUNCTION, &write_cb);
    curl::easy_setopt(self.easy, HEADERFUNCTION, &header_cb);
    curl::easy_setopt(self.easy, CONNECTTIMEOUT, 10L);
    return self;
}

fn Conn* Request.send_only(&self, Allocator allocator)
{
    Conn* conn = alloc::new(allocator, Conn);
    if (conn == null) return null;
    conn.init(allocator, self.easy, self.client);
    curl::easy_setopt(self.easy, WRITEDATA, conn);
    curl::easy_setopt(self.easy, HEADERDATA, conn);
    self.client.add(self.easy);
    return conn;
}

fn Response? Request.send(&self, Allocator allocator)
{
    Conn* conn = self.send_only(allocator);
	defer catch (void)conn.close();
    self.client.wait(conn, fn(c) => c.headers_done)!;
    return resp::new(allocator, self.client, conn);
}
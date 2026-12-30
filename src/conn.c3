module creq;
import std;
import curl;

enum ConnStatus
{
    HEADERS,
    PAUSED,
    STREAMING,
    DONE,
    CLOSED,
}

struct Conn (InStream)
{
    Allocator alloc;
    Client* client;
    Curl* easy;
    bool headers_done, want_body, paused;
    ConnStatus status;
    long code, recv_size;
    OutStream stream;
    sz chunk_size;
    DString headers;
    Deque{char} body_buf;
    CurlResult result;
}


module creq::conn;
import std::io;
import curl;

fn void Conn.init(&self, Allocator allocator, Curl* easy, Client* client)
{
    self.easy = easy;
    self.alloc = allocator;
    self.client = client;
    self.headers.init(allocator);
    self.body_buf.init(allocator);
}

fn void Conn.ensure_paused(&self)
{
    if (self.status != DONE && !self.paused)
    {
        curl::easy_pause(self.easy, creq::CurlPause.RECV);
        self.status = PAUSED;
    }
}

fn void Conn.resume(&self)
{
    self.want_body = true;
    if (self.paused)
    {
        curl::easy_pause(self.easy, creq::CurlPause.CONT);
        self.paused = false;
    }
    self.status = STREAMING;
}

fn char[]? Conn.read_all(&self, Allocator allocator)
{
    self.chunk_size = 0;
    self.resume();
    self.client.wait(self, fn(c) => c.status == DONE)!;
    defer try self.body_buf.clear();
    return alloc::clone_slice(allocator, self.body_buf.entries[:self.body_buf.len()]);
}

fn sz? Conn.read(&self, char[] buf) @dynamic
{
    if (buf.len < self.body_buf.len()) return self.body_buf.pop_first_into(buf).len;
    self.stream = null;
    self.chunk_size = buf.len;
    self.resume();
    self.client.wait(self, fn(c) => c.paused || c.status == DONE)!;
    return self.body_buf.pop_first_into(buf).len;
}

fn char? Conn.read_byte(&self) @dynamic
{
    if (self.status == CLOSED) return io::EOF~;
    if (!self.body_buf.is_empty()) return self.body_buf.pop_first()!!;
    // if (self.status == DONE) return io::EOF~;

    self.stream = null;
    self.chunk_size = 10;
    self.resume();
    self.client.wait(self, fn(c) => c.paused || c.status == DONE)!;
    return self.body_buf.pop_first() ?? io::EOF~;
}

fn long? Conn.write_to(&self, OutStream out) @dynamic
{
    self.recv_size = 0;
    if (!self.body_buf.is_empty()) self.recv_size = out.write(self.body_buf.entries[:self.body_buf.len()])!;

    self.stream = out;
    self.resume();
    self.client.wait(self)!;
    return self.recv_size;
}

fn void? Conn.close(&self) @dynamic
{
    if (self.status == CLOSED) return;
    self.headers.free();
    self.body_buf.free();
    self.client.remove(self.easy);
    curl::easy_cleanup(self.easy);
    self.easy = null;
    self.status = CLOSED;
}
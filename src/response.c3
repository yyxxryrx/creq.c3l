module creq;
import std::collections::map;

typedef Headers = inline HashMap{String, String};

struct Response
{
    Allocator alloc;
    Client* client;
    Conn* conn;
    long code;
    Headers headers;
}

module creq::resp;
import curl;

<*
 @param [&out] headers
*>
fn void parse_headers(Allocator allocator, Headers* headers, String header_text) => @pool()
{
    foreach (line : header_text.tsplit("\n"))
    {
        if (line.contains(":"))
        {
            String[] seg = line.trim().tsplit(":", 2);
            headers.set(seg[0].to_lower_copy(allocator), seg[1][1..]);
        }
    }
}

<*
 @param [&inout] client
 @param [&inout] conn
 @require conn.headers_done
*>
fn Response new(Allocator allocator, Client* client, Conn* conn)
{
    Response resp = { .alloc = allocator, .client = client, .conn = conn, .code = conn.code };
    resp.init(allocator);
    parse_headers(allocator, &resp.headers, conn.headers.str_view());
    return resp;
}

fn void Response.init(&self, Allocator allocator)
{
    self.alloc = allocator;
    self.headers.init(allocator);
}

fn bool Response.is_succ(&self) @inline => self.code >= 200 && self.code < 400;

fn void? Response.close(&self) @maydiscard
{
    foreach (key : self.headers.key_iter()) alloc::free(self.alloc, key);
    self.headers.free();
    self.conn.close()!;
}

fn char[]? Response.data(&self, Allocator allocator) => self.conn.read_all(allocator);

<* @require size > 0 *>
fn char[]? Response.chunk(&self, Allocator allocator, sz size)
{
    char[] buf = alloc::new_array(allocator, char, size);
    defer catch alloc::free(allocator, buf);
    sz len = self.conn.read(buf)!;
	return buf[:len];
}
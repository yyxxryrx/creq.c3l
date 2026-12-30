module creq;
import curl;

struct Client
{
    CurlM* multi;
}

module creq::client;
import std;
import curl;
import creq::req;

fn Client new() => { .multi = curl::multi_init() };

fn void Client.close(&self)
{
    curl::multi_cleanup(self.multi);
}

fn void Client.add(&self, Curl* easy)
{
    log::debug("add: %p", easy);
    curl::multi_add_handle(self.multi, easy);
}

fn void Client.remove(&self, Curl* easy)
{
    curl::multi_remove_handle(self.multi, easy);
}

alias WaitHandle = fn bool(Conn* conn);

excuse NOT_OK;

fn void? Client.wait(&self, Conn* conn, WaitHandle handle = null)
{
    int running = 0;
    do LOOP:
    {
        if (handle != null && handle(conn)) break;

        CurlMResult result = curl::multi_perform(self.multi, &running);
        log::debug("result: %s", result);
        if (result != OK) break;
        log::debug("running: %d", running);

        CurlMsg* msg;
        int left;
        while ((msg = curl::multi_info_read(self.multi, &left)))
        {
            if (msg.msg == DONE && msg.easy_handle == conn.easy)
            {
                log::debug("msg: %s", msg.data.result);
                conn.status = DONE;
                conn.result = msg.data.result;
                if (msg.data.result != OK) return NOT_OK~;
                break LOOP;
            }
        }

        curl::multi_poll(self.multi, null, 0, 100, null);
    } while (running > 0);
}

fn Request Client.get(&self, String url) => req::new(self, url);

module creq_test;
import std;
import creq;

fn int main(String[] args) => @pool()
{
    Client client = client::new();
    defer client.close();

    Response resp = client.get("http://httpbin.org/get").send(tmem)!!;
    defer resp.close();

    if (resp.is_succ())
    {
        io::printfn("Headers: %s", resp.headers);
        io::printn("Body:");

		char[] data = resp.data(tmem)!!;
		io::printn((String)data);
    }
    else
    {
        io::eprintfn("Status code: %d", resp.code);
    }

    return 0;
}
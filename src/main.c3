module creq;
import curl;

fn void init() @init
{
    curl::global_init(ALL);
}

fn void finalizer() @finalizer
{
    curl::global_cleanup();
}
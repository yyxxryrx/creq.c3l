module creq;

const uint CURL_WRITEFUNC_PAUSE = 0x10000001;
const uint CURL_WRITEFUNC_ERROR = 0xFFFFFFFF;

constset CurlPause : inline int
{
    RECV      = 1 << 0,
    RECV_CONT = 0,
    SEND      = 1 << 2,
    SEND_CONT = 0,
    ALL       = RECV | SEND,
    CONT      = RECV_CONT | SEND_CONT
}
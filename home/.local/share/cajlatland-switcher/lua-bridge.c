/* Tiny non-blocking Unix datagram sender for Hyprland's Lua runtime.
 * Never blocks the compositor even if the switcher daemon is stopped. */
#include <lua.h>
#include <lauxlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

static int dgram_fd = -1;

static int l_send(lua_State *L) {
    size_t path_len = 0, data_len = 0;
    const char *path = luaL_checklstring(L, 1, &path_len);
    const char *data = luaL_checklstring(L, 2, &data_len);
    if (dgram_fd < 0)
        dgram_fd = socket(AF_UNIX, SOCK_DGRAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
    if (dgram_fd < 0 || path_len == 0 || path_len >= sizeof(((struct sockaddr_un *)0)->sun_path)) {
        lua_pushboolean(L, 0);
        return 1;
    }
    struct sockaddr_un addr;
    memset(&addr, 0, sizeof addr);
    addr.sun_family = AF_UNIX;
    memcpy(addr.sun_path, path, path_len + 1);
    ssize_t sent = sendto(dgram_fd, data, data_len, MSG_DONTWAIT | MSG_NOSIGNAL,
                          (const struct sockaddr *)&addr, sizeof addr);
    lua_pushboolean(L, sent == (ssize_t)data_len);
    return 1;
}

int luaopen_switcher_bridge(lua_State *L) {
    lua_newtable(L);
    lua_pushcfunction(L, l_send);
    lua_setfield(L, -2, "send");
    return 1;
}

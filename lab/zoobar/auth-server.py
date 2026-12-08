#!/usr/bin/python
import rpclib, sys
from debug import *
import auth

class AuthRpcServer(rpclib.RpcServer):
    def rpc_login(self, username, password):
        return auth.login(username, password)
    def rpc_register(self, username, password):
        return auth.register(username, password)
    def rpc_check_token(self, username, token):
        return auth.check_token(username, token)

(_, dummy_zookld_fd, sockpath) = sys.argv
AuthRpcServer().run_sockpath_fork(sockpath)
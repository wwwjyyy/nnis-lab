#!/usr/bin/python
import rpclib, sys
from debug import *
import auth_client as auth
import bank

class BankRpcServer(rpclib.RpcServer):
    def rpc_create_account(self, username):
        return bank.create_account(username)
    
    def rpc_transfer(self, sender, recipient, zoobars, token):
        if not auth.check_token(sender, token):
            raise Exception("invalid token")
        return bank.transfer(sender, recipient, zoobars)
    
    def rpc_balance(self, username):
        return bank.balance(username)
    
    def rpc_get_log(self, username):
        return [{'id': t.id, 'sender': t.sender, 'recipient': t.recipient,
                'amount': t.amount, 'time': t.time}
                for t in bank.get_log(username)]

(_, dummy_zookld_fd, sockpath) = sys.argv
BankRpcServer().run_sockpath_fork(sockpath)
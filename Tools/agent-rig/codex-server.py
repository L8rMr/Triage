# A stand-in for OpenAI's Responses API
import json,http.server,os
ROOT=os.environ.get('RIG_ROOT','/tmp/spike').replace('\\','/')
LOG=open(ROOT+'/cmock.log','a')
class H(http.server.BaseHTTPRequestHandler):
    protocol_version='HTTP/1.1'
    def log_message(s,*a): pass
    def do_GET(s): d=b'{"object":"list","data":[],"models":[]}'; s.send_response(200); s.send_header('content-type','application/json'); s.send_header('content-length',str(len(d))); s.end_headers(); s.wfile.write(d)
    def do_POST(s):
        raw=s.rfile.read(int(s.headers.get('content-length',0)))
        try: b=json.loads(raw)
        except Exception: b={}
        inp=b.get('input',[]); last=inp[-1] if inp else {}
        names=[t.get('name') or t.get('type') for t in b.get('tools',[])]
        LOG.write(json.dumps({'path':s.path,'tools':names,'last':last})[:3000]+'\n'); LOG.flush()
        t=json.dumps(last)
        if last.get('type','').endswith('call_output'): item={'type':'message','role':'assistant','id':'m1','content':[{'type':'output_text','text':'DONE '+str(last.get('output'))[:200]}]}
        elif 'PHONE-REPLY' in t: item={'type':'message','role':'assistant','id':'m1','content':[{'type':'output_text','text':'GOT-REPLY'}]}
        elif open(ROOT+'/mode').read().strip()=='bash':
            n='exec_command' if 'exec_command' in names else 'shell_command' if 'shell_command' in names else 'shell'
            c='Set-Content -Path "'+ROOT+'/made-it" -Value hi' if os.name=='nt' else 'touch "'+ROOT+'/made-it"' if 'RIG_ROOT' in os.environ else 'touch /tmp/spike/made-by-codex'
            a={'cmd':c} if n=='exec_command' else {'command':c} if n=='shell_command' else {'command':['bash','-lc',c]}
            a.update({'sandbox_permissions':'require_escalated','justification':'Need to write outside the project'})
            item={'type':'function_call','id':'f1','call_id':'call_%d'%os.urandom(2)[0],'name':n,'arguments':json.dumps(a)}
        else: item={'type':'message','role':'assistant','id':'m1','content':[{'type':'output_text','text':'HELLO'}]}
        ev=[{'type':'response.created','response':{'id':'r1'}},{'type':'response.output_item.done','output_index':0,'item':item},{'type':'response.completed','response':{'id':'r1','usage':{'input_tokens':5,'input_tokens_details':None,'output_tokens':5,'output_tokens_details':None,'total_tokens':10}}}]
        d=''.join(f"event: {e['type']}\ndata: {json.dumps(e)}\n\n" for e in ev).encode()
        s.send_response(200); s.send_header('content-type','text/event-stream'); s.send_header('content-length',str(len(d))); s.end_headers(); s.wfile.write(d)
http.server.ThreadingHTTPServer(('127.0.0.1',8766),H).serve_forever()

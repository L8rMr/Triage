# A stand-in for Anthropic's API: the first turn asks for a tool, the next one says it's done.
import json,sys,http.server,os
ROOT=os.environ.get('RIG_ROOT','/tmp/spike').replace('\\','/')
LOG=open(ROOT+'/mock.log','a')
MODE=lambda: open(ROOT+'/mode').read().strip()
FILE=ROOT+('/made-it' if 'RIG_ROOT' in os.environ else '/proj/made-it')
class H(http.server.BaseHTTPRequestHandler):
    protocol_version='HTTP/1.1'
    def log_message(s,*a): pass
    def do_GET(s): s.send_response(200); s.send_header('content-length','2'); s.end_headers(); s.wfile.write(b'{}')
    def do_HEAD(s): s.send_response(200); s.send_header('content-length','0'); s.end_headers()
    def do_POST(s):
        b=json.loads(s.rfile.read(int(s.headers.get('content-length',0))) or '{}')
        if 'count_tokens' in s.path: return s.js({'input_tokens':10})
        if '/messages' not in s.path: return s.js({})
        msgs=b.get('messages',[]); tools=[t.get('name') for t in b.get('tools',[])]
        last=msgs[-1] if msgs else {}; c=last.get('content')
        res=[x for x in c if isinstance(x,dict) and x.get('type')=='tool_result'] if isinstance(c,list) else []
        text=json.dumps(c)
        LOG.write(json.dumps({'tools':len(tools),'last':text[-900:],'result':res})+'\n'); LOG.flush()
        m=MODE()
        if res or not tools: blocks=[('text','DONE '+(json.dumps(res[0].get('content'))[:200] if res else 'ok'))]
        elif 'PHONE-REPLY' in text: blocks=[('text','GOT-REPLY')]
        elif m=='bash': blocks=[('tool','Bash' if 'Bash' in tools else 'PowerShell',{'command':'touch "'+FILE+'"','description':'Make a file'})]
        elif m=='ask': blocks=[('tool','AskUserQuestion',{'questions':[{'question':'Which color?','header':'Color','options':[{'label':'Red','description':'r'},{'label':'Blue','description':'b'}],'multiSelect':False}]})]
        else: blocks=[('text','HELLO')]
        s.sse(b.get('model','m'),blocks)
    def js(s,o):
        d=json.dumps(o).encode(); s.send_response(200); s.send_header('content-type','application/json'); s.send_header('content-length',str(len(d))); s.end_headers(); s.wfile.write(d)
    def sse(s,model,blocks):
        out=[]
        def e(t,o): out.append(f'event: {t}\ndata: {json.dumps(dict(o,type=t))}\n\n')
        e('message_start',{'message':{'id':'msg_1','type':'message','role':'assistant','model':model,'content':[],'stop_reason':None,'stop_sequence':None,'usage':{'input_tokens':5,'output_tokens':1}}})
        for i,b in enumerate(blocks):
            if b[0]=='text':
                e('content_block_start',{'index':i,'content_block':{'type':'text','text':''}}); e('content_block_delta',{'index':i,'delta':{'type':'text_delta','text':b[1]}})
            else:
                e('content_block_start',{'index':i,'content_block':{'type':'tool_use','id':'toolu_%d'%os.urandom(3)[0],'name':b[1],'input':{}}}); e('content_block_delta',{'index':i,'delta':{'type':'input_json_delta','partial_json':json.dumps(b[2])}})
            e('content_block_stop',{'index':i})
        e('message_delta',{'delta':{'stop_reason':'tool_use' if blocks[-1][0]=='tool' else 'end_turn','stop_sequence':None},'usage':{'output_tokens':9}}); e('message_stop',{})
        d=''.join(out).encode(); s.send_response(200); s.send_header('content-type','text/event-stream'); s.send_header('content-length',str(len(d))); s.end_headers(); s.wfile.write(d)
http.server.ThreadingHTTPServer(('127.0.0.1',8765),H).serve_forever()

V = "1.1.15"
NAME = {"en-US": ("Triage: Control Your Mac & PC", "Remote Desktop & AI Alerts"), "es-MX": ("Triage: Control de Mac y PC", "Escritorio remoto y alertas IA")}
KEYWORDS = {"en-US": "monitor,system,screen,cpu,temp,ram,activity,task,manager,mouse,keyboard,widget,agent,windows,files"}   # es-MX keeps its own
PROMO = {"en-US": "Control your Mac or PC from your iPhone, approve your AI agent from anywhere, and quit what’s slowing your computer down. Pro is one small payment, for good."}
# 1.1.14 never reached anyone, so its What's New stays and the icon joins the list
ICON = {"en-US": ("\n\nPlus an app lock", "\n\n• A NEW ICON: Your computer, its pulse, and a check, because you can say yes from your phone."),
        "es-MX": ("\n\nAdemás, bloqueo", "\n\n• NUEVO ÍCONO: Tu computadora, su pulso y una marca de verificación, porque puedes decir que sí desde tu teléfono.")}
# small edits to the description that's already live, so nothing else in it changes
EDITS = {"en-US": [
    ("Remote desktop, system monitor, and AI alerts for your Mac or PC, right on your iPhone.", "Control your Mac or PC from your iPhone, approve your AI agent from anywhere, and see what’s slowing your computer down."),
    ("• AI alerts: when Claude Code, Codex, or another agent stops at", "• AI approvals: when Claude Code or Codex wants to run something, read it, then approve or deny it\n• AI alerts: when your agent stops at"),
    ("• Free Up Space: safe cleanup where everything goes to the Trash first\n", "• Free Up Space: safe cleanup where everything goes to the Trash first\n• Tools: edit PDFs, convert files, find duplicates, and more\n"),
], "es-MX": [("Escritorio remoto, monitor del sistema y alertas de IA para tu Mac o PC, en tu iPhone.", "Controla tu Mac o PC desde tu iPhone, aprueba lo que pide tu agente de IA desde donde estés y ve qué está frenando tu computadora.")]}
for l, (n, s) in NAME.items(): assert len(n) <= 30 and len(s) <= 30, (l, len(n), len(s))
for k in KEYWORDS.values(): assert len(k) <= 100, len(k)
for p in PROMO.values(): assert len(p) <= 170, len(p)

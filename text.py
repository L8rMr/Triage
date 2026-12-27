V = "1.1.19"
NAME = {"en-US": ("Triage: Control Your Mac & PC", "Remote Desktop & AI Alerts"), "es-MX": ("Triage: Control de Mac y PC", "Escritorio remoto y alertas IA")}
KEYWORDS = {"en-US": "monitor,system,screen,cpu,temp,ram,activity,task,manager,mouse,keyboard,widget,agent,windows,files"}   # es-MX keeps its own
PROMO = {"en-US": "Control your Mac or PC from your iPhone, approve your AI agent from anywhere, and quit what’s slowing your computer down. The full version is one payment, for good.",
         "es-MX": "El pulso de tu Mac o PC, en tu iPhone. Cierra lo que la frena, controla la pantalla y recibe un aviso de tu agente de IA. La versión completa es un solo pago."}
NEW = {"en-US": """• SLUMBER PARTY: A new theme, straight from a late-90s sleepover. Your computer’s name is spelled in beads, and storage and memory fill up like lip gloss.

• ALERTS OPEN RIGHT AWAY: Tap “Claude needs you” and see what it said at once, even while your computer is locked or still connecting. If it’s waiting for an answer, you can answer right there.

• PAST ALERTS SAY MORE: Alerts now shows each message, and you can open it again.

• Fixes and polish across the app.""",
       "es-MX": """• SLUMBER PARTY: Un tema nuevo, como una pijamada de finales de los 90. El nombre de tu computadora va en cuentas, y el almacenamiento y la memoria se llenan como brillo labial.

• LAS ALERTAS SE ABREN AL INSTANTE: Toca “Claude needs you” y mira de inmediato qué dijo, aunque tu computadora esté bloqueada o todavía conectándose. Si espera una respuesta, puedes contestar ahí mismo.

• LAS ALERTAS ANTERIORES DICEN MÁS: Alertas muestra cada mensaje, y puedes abrirlo de nuevo.

• Correcciones y mejoras en toda la app."""}
# small edits to the description that's already live, so nothing else in it changes
EDITS = {"en-US": [("• 15 themes, each with its own layout\n", "• 16 themes, each with its own layout\n")],
         "es-MX": [("• 15 temas, cada uno con su propio diseño\n", "• 16 temas, cada uno con su propio diseño\n")]}
for l, (n, s) in NAME.items(): assert len(n) <= 30 and len(s) <= 30, (l, len(n), len(s))
for k in KEYWORDS.values(): assert len(k) <= 100, len(k)
for p in PROMO.values(): assert len(p) <= 170, len(p)
for w in NEW.values(): assert len(w) <= 4000, len(w)

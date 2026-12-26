python -m pip install -q comtypes pillow pywin32 psutil 2>&1 | grep -iE "^error" 
dotnet tool install -g dotnet-stack 2>&1 | grep -iE "error"
export PATH="$PATH:$HOME/.dotnet/tools"
mkdir -p out/tw2
timeout ${LIMIT:-2060} python -u -X utf8 .github/try/drive.py "$(cat .github/try/THEMES)" out/tw2 2>&1
echo "driver ended $?"

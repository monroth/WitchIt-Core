local R={native={}}
local report=dofile('candidate/runtime-source/Core/report.lua')(R)
assert(report.crc32('hello')==0x3610A686,'CRC-32 of a known string')
local path=os.tmpname()
local out=assert(io.open(path,'wb'))
out:write(report.zip({{name='a/log.txt',bytes='hello'},{name='b.json',bytes='{}'}}));out:close()
local check=io.popen('python3 -c "import zipfile,sys;z=zipfile.ZipFile(sys.argv[1]);assert(z.testzip() is None);print(z.read(chr(97)+chr(47)+chr(108)+chr(111)+chr(103)+chr(46)+chr(116)+chr(120)+chr(116)).decode())" '..path)
assert(check:read('*a'):find('hello',1,true),'an archive any zip tool opens')
check:close();os.remove(path)
-- The state of this moment (Save report's now.txt) is the report's, out of Core's session module (review 11-22): the
-- session, the options in force, the game's objects (none here) and every mod's states.
ForEachUObject=function() end;FindFirstOf=function() end;FindAllOf=function() return {} end;FName=function(s) return s end
local C={level=function() return 'Stoneage' end,options=function(s) return s.gi.options end}
R={native={file_list=function() return {} end},saved_root='/saved/',valid=function(v) return v end,json={encode=function() return '{}' end}}
report=dofile('candidate/runtime-source/Core/report.lua')(R,C)
local text=report.now({role='host',mode='monroth.fap',gi=nil},{['FillAPotPlus\0Start']='waiting'})
assert(text:find('Session: role host, mode monroth.fap, level Stoneage',1,true) and text:find('Game state: none',1,true)
    and text:find('FillAPotPlus / Start: waiting',1,true),'The session, the game\'s objects and every mod\'s states')
assert(report.describe(42)=='42' and report.describe(nil)=='nil','A plain value as itself')
print('PASS bug report archive')

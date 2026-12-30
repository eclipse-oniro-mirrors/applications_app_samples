@echo off

cd %~dp0
cd ..
cd

node script\copy.js library\src\main\ets\components\dyn\DataModel.ts   library\src\main\ets\components\sta\DataModel.ats
@REM node script\copy.js library\src\main\ets\components\dyn\DataParser.ts  library\src\main\ets\components\sta\DataParser.ats
@REM node script\copy.js library\src\main\ets\components\dyn\DataSource.ts  library\src\main\ets\components\sta\DataSource.ats
@REM node script\copy.js library\src\main\ets\components\dyn\FLCardData.ts  library\src\main\ets\components\sta\FLCardData.ats
node script\copy.js library\src\main\ets\components\dyn\IndexDyn.ts    library\src\main\ets\components\sta\IndexSta.ats
@REM node script\copy.js library\src\main\ets\components\dyn\CommonType.ts  library\src\main\ets\components\sta\CommonType.ats
node script\copy.js library\src\main\ets\components\dyn\Workload.ts  library\src\main\ets\components\sta\Workload.ats

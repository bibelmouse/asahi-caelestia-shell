// Kernel and Apple SMC sampling. Missing data stays absent.
QElapsedTimer metricsTime;
QMap<QString,QPair<qint64,qint64>> lastCounters;
Q_INVOKABLE QVariantMap sample(bool detailed){
    QVariantMap m;
    auto basic=[&](QString k,QString path){
        bool ok;auto n=readFile(path).trimmed().toInt(&ok);
        if(ok)m[k]=n;
    };
    basic("battery","/sys/class/power_supply/macsmc-battery/capacity");
    basic("ac","/sys/class/power_supply/macsmc-ac/online");
    m["charging"]=QString::fromUtf8(readFile("/sys/class/power_supply/macsmc-battery/status").trimmed());
    m["clock"]=QTime::currentTime().toString("HH:mm");
    if(!detailed)return m;
    const double seconds=metricsTime.isValid()?metricsTime.restart()/1000.:0;
    if(!metricsTime.isValid())metricsTime.start();
    auto count=[&](QString key,qint64 value,qint64 total=0){
        auto old=lastCounters.value(key);
        if(lastCounters.contains(key)&&value>=old.first&&seconds>0){
            if(total>old.second)m[key]=qRound(100.*(value-old.first)/(total-old.second));
            else if(total==0)m[key]=(value-old.first)/seconds;
        }
        lastCounters[key]={value,total};
    };
    qint64 busy[2]={},total[2]={};
    for(auto line:readFile("/proc/stat").split('\n')){
        if(!line.startsWith("cpu"))break;
        auto f=line.simplified().split(' ');
        if(f.size()<9)continue;
        qint64 t=0;
        for(int i=1;i<=8;i++)t+=f[i].toLongLong();
        auto b=t-f[4].toLongLong()-f[5].toLongLong();
        if(f[0]=="cpu"){count("cpu",b,t);continue;}
        auto cap=readFile("/sys/devices/system/cpu/"+f[0]+"/cpu_capacity").toInt();
        if(cap==493||cap==1024){busy[cap==1024]+=b;total[cap==1024]+=t;}
    }
    if(total[0])count("efficiency",busy[0],total[0]);
    if(total[1])count("performance",busy[1],total[1]);
    QMap<QByteArray,qint64> memory;
    for(auto line:readFile("/proc/meminfo").split('\n')){
        auto f=line.simplified().split(' ');
        if(f.size()>1)memory[f[0]]=f[1].toLongLong();
    }
    if(memory["MemTotal:"]&&memory.contains("MemAvailable:"))m["ram"]=qRound(100.-100.*memory["MemAvailable:"]/memory["MemTotal:"]);
    if(memory["SwapTotal:"])m["swap"]=qRound(100.-100.*memory["SwapFree:"]/memory["SwapTotal:"]);
    auto z=readFile("/sys/block/zram0/mm_stat").simplified().split(' ');
    if(z.size()>2)m["zram"]=z[2].toDouble()/1048576.;
    qint64 bytes=0;
    bool net=false;
    for(auto line:readFile("/proc/net/dev").split('\n')){
        auto f=line.simplified().split(' ');
        if(f.size()>10&&f[0].endsWith(':')&&f[0]!="lo:"){net=true;bytes+=f[1].toLongLong()+f[9].toLongLong();}
    }
    if(net)count("network",bytes);
    auto io=readFile("/sys/block/nvme0n1/stat").simplified().split(' ');
    if(io.size()>7)count("ssd",512*(io[2].toLongLong()+io[6].toLongLong()));
    auto sensor=[&](QString k,QString path,double scale=1){
        bool ok;auto n=readFile(path).trimmed().toDouble(&ok);
        if(ok)m[k]=n/scale;
    };
    for(auto node:QDir("/sys/class/hwmon").entryList({"hwmon*"},QDir::Dirs)){
        auto dir="/sys/class/hwmon/"+node+"/";
        if(readFile(dir+"name").trimmed()!="macsmc_hwmon")continue;
        sensor("fan",dir+"fan1_input");
        const QMap<QString,QString> labels={{"Total System Power","power"},{"NAND Flash Temperature","nand"},{"Battery Hotspot","batteryTemp"},{"Charge Regulator Temp","chargerTemp"},{"WiFi/BT Module Temp","radioTemp"}};
        for(auto file:QDir(dir).entryList({"*_label"},QDir::Files)){
            auto key=labels.value(QString::fromUtf8(readFile(dir+file).trimmed()));
            if(!key.isEmpty())sensor(key,dir+file.replace("_label","_input"),key=="power"?1e6:1e3);
        }
    }

    return m;
}

    QProcess recorder, sinkQuery;
    QByteArray samples;
    QString sink;
    // Keep only an amplitude history, never a recording. One point per 25 ms.
    std::array<double,200> levels{};
    int cursor=0, block=0;
    double energy=0;
    QElapsedTimer fresh;
    void resetMeter(){
        levels.fill(0);cursor=block=0;energy=0;samples.clear();fresh.invalidate();
    }
    void feedMeter(const QByteArray &pcm){
        const int offset=samples.size()&1;
        samples+=pcm;
        auto start=samples.size()-pcm.size()-offset;
        for(auto j=start;j+1<samples.size();j+=2){
            const double x=qFromLittleEndian<qint16>(samples.constData()+j)/32768.;
            energy+=x*x;
            if(++block==400){
                levels[cursor]=std::sqrt(energy/block);
                cursor=(cursor+1)%levels.size();
                block=0;energy=0;
            }
        }
        if(samples.size()>1024)samples.remove(0,(samples.size()-1024)&~1);
        fresh.restart();
    }
    Q_INVOKABLE QVariantList waveform(){
        QVariantList result;
        if(!listen||!fresh.isValid()||fresh.elapsed()>300)return result;
        double peak=*std::max_element(levels.begin(),levels.end());
        if(peak<.0001)return result;
        for(size_t j=0;j<levels.size();j++){
            double v=levels[(cursor+j)%levels.size()];
            result<<std::pow(v/std::max(.045,peak),.8);
        }
        return result;
    }
    bool listen=false;
    Q_INVOKABLE void audio(bool want) {
        listen=want;
        if(!want){
            recorder.kill();sink.clear();resetMeter();return;
        }
        if(sinkQuery.state()==QProcess::NotRunning)
            sinkQuery.start("/usr/bin/pactl",{"get-default-sink"});
    }
    void setupAudio(){
        connect(&sinkQuery,&QProcess::finished,this,[this](int code){
            auto next=QString::fromUtf8(sinkQuery.readAllStandardOutput().trimmed());
            if(!listen||code||!QRegularExpression("^[a-zA-Z0-9._-]+$").match(next).hasMatch()){
                sink.clear();recorder.kill();resetMeter();return;
            }
            if(next==sink&&recorder.state()==QProcess::Running)return;
            if(recorder.state()!=QProcess::NotRunning){recorder.kill();return;}
            sink=next;resetMeter();
            recorder.start("/usr/bin/parecord",{"--raw","--format=s16le","--rate=16000","--channels=1","--latency-msec=40","--device="+sink+".monitor"});
        });
        connect(&recorder,&QProcess::finished,this,[this]{
            resetMeter();
            if(listen&&!sink.isEmpty())QTimer::singleShot(1000,this,[this]{if(listen)audio(true);});
        });
        connect(&recorder,&QProcess::readyReadStandardOutput,this,[this]{
            auto pcm=recorder.readAllStandardOutput();
            if(listen&&!pcm.isEmpty())feedMeter(pcm);
        });
    }
    Q_INVOKABLE QVariantList spectrum(){
        QVariantList bins;
        if(!listen||samples.size()<1024||!fresh.isValid()||fresh.elapsed()>300)return bins;
        std::array<double,512> window;
        for(int j=0;j<512;j++)
            window[j]=qFromLittleEndian<qint16>(samples.constData()+2*j)/32768.*(.5-.5*std::cos(2*M_PI*j/511));
        for(int i=0;i<32;i++){
            const double w=2*M_PI*2*std::pow(110.,i/31.)/512;
            const double k=2*std::cos(w);
            double a=0,b=0;
            for(int j=0;j<512;j++){
                double c=window[j]+k*a-b;b=a;a=c;
            }
            bins<<std::min(1.,std::log1p(std::sqrt(std::max(0.,a*a+b*b-k*a*b)))/4.);
        }
        return bins;
    }

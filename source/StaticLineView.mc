using Toybox.WatchUi;
using Toybox.Graphics as G;
using Toybox.Sensor;
using Toybox.ActivityRecording as AR;
using Toybox.FitContributor as FIT;
using Toybox.Timer;
using Toybox.System;
using Toybox.Position;
class StaticLineView extends WatchUi.View {
    var model; var session=null; var timer=null; var startMs=0; var fields=[];
    var mode=0;
    var accelOn=false; var rate=0; var status="OFFLINE RECORDER";
    var gpsRequested=false; var gpsOn=false; var gpsFix=false; var gpsError=false;
    function gpsLabel() {
        if (gpsError) { return "GPS: ERROR"; }
        if (!gpsRequested) { return "GPS: OFF"; }
        if (!gpsOn) { return "GPS: ON (not active)"; }
        if (gpsFix) { return "GPS: FIX"; }
        return "GPS: SEARCHING";
    }
    function onPosition(info as Position.Info) as Void {
        if (!gpsOn) { return; }
        gpsFix=(info.position!=null && (info.accuracy==Position.QUALITY_GOOD || info.accuracy==Position.QUALITY_USABLE));
        WatchUi.requestUpdate();
    }
    function startGps() {
        gpsError=false; gpsFix=false;
        if (!gpsRequested || gpsOn) { return; }
        try {
            gpsOn=true;
            Position.enableLocationEvents(Position.LOCATION_CONTINUOUS,method(:onPosition));
        } catch(e) { gpsOn=false; gpsError=true; }
    }
    function stopGps() {
        if (gpsOn) {
            try { Position.enableLocationEvents(Position.LOCATION_DISABLE,null); }
            catch(e) { gpsError=true; return; }
            gpsOn=false;
        }
        gpsFix=false; gpsError=false;
    }
    function toggleGps() {
        if (mode!=0) { return true; }
        gpsRequested=!gpsRequested;
        if (gpsRequested) { startGps(); } else { stopGps(); }
        WatchUi.requestUpdate(); return true;
    }
    function initialize() { View.initialize(); model=new JumpModel(); }
    function elapsed() { return (System.getTimer()-startMs)/1000.0; }
    function addField(name,id,units,summary) {
        var kind=FIT.MESG_TYPE_RECORD; if (summary) { kind=FIT.MESG_TYPE_SESSION; }
        fields.add(session.createField(name,id,FIT.DATA_TYPE_FLOAT,{:mesgType=>kind,:units=>units}));
    }
    function begin() {
        if (!gpsRequested && gpsOn) { status="GPS STOP ERROR"; return; }
        model=new JumpModel(); fields=[]; startMs=System.getTimer();
        if (gpsRequested && !gpsOn) { startGps(); }
        try {
            session=AR.createSession({:name=>"StaticLine",:sport=>AR.SPORT_GENERIC});
            addField("SL Altitude",0,"m",false); addField("SL Down Speed",1,"m/s",false);
            addField("SL Wrist Peak",2,"g",false); addField("SL Phase",3,"",false);
            addField("SL Heart Rate",4,"bpm",false); addField("SL Pre HR Mean",5,"bpm",true);
            addField("SL Pre HR Peak",6,"bpm",true); addField("SL Descent Mean",7,"m/s",true);
            addField("SL Landing Wrist Peak",8,"g",true); addField("SL Airborne Estimate",9,"s",true);
            addField("SL Max Down Speed",10,"m/s",true); addField("SL Accel Samples",11,"samples",true);
            if (!session.start()) { session.discard(); session=null; status="START FAILED"; return; }
        } catch(e) { status="FIT START ERROR"; if(session!=null){session.discard();session=null;} return; }
        mode=1; status="RECORDING";
        try { Sensor.setEnabledSensors([Sensor.SENSOR_HEARTRATE]); } catch(e) { status="HR UNAVAILABLE"; }
        try {
            rate=Sensor.getMaxSampleRate(); if (rate>50) { rate=50; }
            if (rate>0) { Sensor.registerSensorDataListener(method(:onAccel),{:period=>1,:accelerometer=>{:enabled=>true,:sampleRate=>rate}}); accelOn=true; }
        } catch(e) { accelOn=false; rate=0; status="NO ACCEL DATA"; }
        timer=new Timer.Timer(); timer.start(method(:onTick),1000,true); WatchUi.requestUpdate();
    }
    function put(i,value) { if(value!=null && fields.size()>i) { fields[i].setData(value.toFloat()); } }
    function onTick() as Void {
        if (mode!=1) { return; }
        var s=Sensor.getInfo(); model.tick(elapsed(),s.altitude,s.heartRate);
        put(0,model.alt); put(1,model.speed); put(2,model.batchG); put(3,model.phase); put(4,model.hr);
        model.batchG=null; WatchUi.requestUpdate();
    }
    function onAccel(data as Sensor.SensorData) as Void {
        if (mode!=1 || data.accelerometerData==null) { return; }
        var a=data.accelerometerData;
        if(a.x!=null && a.y!=null && a.z!=null) { model.acceleration(elapsed(),a.x,a.y,a.z); }
    }
    function stopSensors() {
        if (timer!=null) { timer.stop(); timer=null; }
        if (accelOn) { Sensor.unregisterSensorDataListener(); accelOn=false; }
        stopGps();
        Sensor.setEnabledSensors([]);
    }
    function review() {
        put(5,model.meanHr()); put(6,model.prePeak); put(7,model.meanSpeed()); put(8,model.impact);
        put(9,model.duration()); if(model.phase==2){put(10,model.maxSpeed);} put(11,model.samples);
        if (!session.stop()) { status="STOP FAILED"; WatchUi.requestUpdate(); return; }
        stopSensors(); mode=2; status="REVIEW ESTIMATES"; WatchUi.requestUpdate();
    }
    function select() {
        if(mode==0){begin();}
        else if(mode==1){review();}
        else if(mode==2){ if(session.save()){session=null;mode=3;status="FIT SAVED";}else{status="SAVE FAILED; RETRY";} }
        else { mode=0;gpsRequested=false;stopGps();status="READY"; }
        WatchUi.requestUpdate();
    }
    function back() {
        if(mode==1){return true;}
        if(mode==2){ if(session.discard()){session=null;mode=0;gpsRequested=false;stopGps();status="DISCARDED";}else{status="DISCARD FAILED";} WatchUi.requestUpdate();return true; }
        return false;
    }
    function cleanup() { stopGps(); if(mode==1){stopSensors();} if(session!=null){if(session.isRecording()){session.stop();}session.discard();session=null;} }
    function fmt(v,pattern) { if(v==null){return "--";} return v.format(pattern); }
    function label(dc,y,txt,font,color) { dc.setColor(color,G.COLOR_TRANSPARENT);dc.drawText(dc.getWidth()/2,y,font,txt,G.TEXT_JUSTIFY_CENTER); }
    function onUpdate(dc) {
        dc.setColor(G.COLOR_WHITE,G.COLOR_BLACK); dc.clear();
        var h=dc.getHeight(); var mint=0x71D8BE; var gray=0xB6C0C5;
        label(dc,h*0.10,"STATICLINE",G.FONT_SMALL,mint);
        if(mode==0){
            label(dc,h*0.28,"READY",G.FONT_LARGE,G.COLOR_WHITE);
            label(dc,h*0.48,gpsLabel(),G.FONT_SMALL,gray);
            label(dc,h*0.60,"MENU: toggle GPS",G.FONT_XTINY,gray);
            label(dc,h*0.76,"START: record",G.FONT_SMALL,mint);
        }else if(mode==1){
            var p="WAITING";if(model.phase==1){p="DESCENT EST.";}if(model.phase==2){p="LANDING EST.";}
            label(dc,h*0.23,p,G.FONT_SMALL,gray);
            label(dc,h*0.32,fmt(model.hr,"%d")+" bpm",G.FONT_LARGE,G.COLOR_WHITE);
            label(dc,h*0.53,fmt(model.speed,"%.1f")+" m/s down",G.FONT_SMALL,mint);
            label(dc,h*0.64,fmt(elapsed(),"%.0f")+" s | "+rate+" Hz req",G.FONT_XTINY,gray);
            label(dc,h*0.76,"START: review",G.FONT_SMALL,gray);
        }else{
            label(dc,h*0.22,status,G.FONT_SMALL,mint);
            label(dc,h*0.34,fmt(model.duration(),"%.0f")+" s / "+fmt(model.meanSpeed(),"%.1f")+" m/s",G.FONT_SMALL,G.COLOR_WHITE);
            label(dc,h*0.47,fmt(model.impact,"%.1f")+" g wrist peak",G.FONT_MEDIUM,G.COLOR_WHITE);
            label(dc,h*0.61,fmt(model.meanHr(),"%.0f")+" bpm pre avg",G.FONT_SMALL,gray);
            if(mode==2){label(dc,h*0.76,"START save / BACK discard",G.FONT_XTINY,mint);}else{label(dc,h*0.76,"START: new",G.FONT_SMALL,mint);}
        }
        if(mode<2){label(dc,h*0.87,mode==1?gpsLabel():status,G.FONT_XTINY,gray);}
    }
}

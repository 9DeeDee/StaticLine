// Experimental retrospective classifier. No guidance or alarms.
using Toybox.Math;
class JumpModel {
    var phase = 0;
    var hr = null; var prePeak = null; var preSum = 0.0; var preN = 0;
    var alt = null; var speed = null; var maxSpeed = null;
    var exitTime = null; var landTime = null; var exitAlt = null; var landAlt = null;
    var firstDown = null; var firstDownAlt = null; var downN = 0; var flatN = 0;
    var lastAlt = null; var lastTime = null;
    var batchG = null; var impact = null; var samples = 0;
    var history = []; var lastMotionTime = null;
    function initialize() {}
    function tick(t, altitude, heart) {
        hr = heart;
        if (phase == 0 && heart != null && heart > 0) {
            preSum += heart; preN += 1;
            if (prePeak == null || heart > prePeak) { prePeak = heart; }
        }
        alt = altitude;
        if (altitude == null) { lastAlt = null; lastTime = null; speed = null; downN = 0; flatN = 0; return; }
        if (lastAlt == null) { lastAlt = altitude; lastTime = t; return; }
        var dt = t - lastTime;
        if (dt < 0.5) { return; }
        if (dt > 2.5) { speed = null; downN = 0; flatN = 0; lastAlt = altitude; lastTime = t; return; }
        var v = (lastAlt - altitude) / dt;
        var priorAlt = lastAlt; var priorTime = lastTime;
        lastAlt = altitude; lastTime = t;
        speed = v;
        if (phase == 0) {
            if (v >= 2.0) {
                if (downN == 0) { firstDown = priorTime; firstDownAlt = priorAlt; maxSpeed = v; }
                downN += 1;
                if (v > maxSpeed) { maxSpeed = v; }
                if (downN >= 3) { phase = 1; exitTime = firstDown; exitAlt = firstDownAlt; lastMotionTime = t; }
            } else { downN = 0; maxSpeed = null; }
        } else if (phase == 1) {
            if (maxSpeed == null || v > maxSpeed) { maxSpeed = v; }
            if (v > 1.0 || v < -1.0) { flatN = 0; lastMotionTime = t; }
            else {
                if (flatN == 0) { landTime = priorTime; landAlt = priorAlt; }
                flatN += 1;
                if (flatN >= 4 && t - exitTime >= 8) {
                    phase = 2; impact = null;
                    for (var i=0; i<history.size(); i+=1) {
                        var b = history[i];
                        if (b[0] >= landTime-2 && b[0] <= landTime+2 && (impact == null || b[1] > impact)) { impact = b[1]; }
                    }
                }
            }
        }
    }
    function acceleration(t, x, y, z) {
        var n=x.size(); if (y.size()<n) { n=y.size(); } if (z.size()<n) { n=z.size(); }
        if (n == 0) { return; }
        var peak=0.0;
        for (var i=0; i<n; i+=1) {
            var a=x[i]/1000.0; var b=y[i]/1000.0; var c=z[i]/1000.0;
            var g=Math.sqrt(a*a+b*b+c*c);
            if (g>peak) { peak=g; }
        }
        samples+=n; if(batchG==null || peak>batchG){batchG=peak;}
        history.add([t,peak]); if (history.size()>12) { history=history.slice(1,null); }
        if (phase==2 && landTime!=null && t>=landTime-2 && t<=landTime+2 && (impact==null || peak>impact)) { impact=peak; }
    }
    function duration() { if (phase!=2 || landTime==null || exitTime==null) { return null; } return landTime-exitTime; }
    function meanSpeed() { var d=duration(); if (d==null || d<=0) { return null; } return (exitAlt-landAlt)/d; }
    function meanHr() { if (preN==0) { return null; } return preSum/preN; }
}

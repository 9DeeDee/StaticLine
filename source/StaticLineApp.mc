using Toybox.Application;
using Toybox.WatchUi;
class StaticLineApp extends Application.AppBase {
    var view;
    function initialize() { AppBase.initialize(); }
    function getInitialView() { view=new StaticLineView(); return [view,new StaticLineDelegate(view)]; }
    function onStop(state) { if (view!=null) { view.cleanup(); } }
}
class StaticLineDelegate extends WatchUi.BehaviorDelegate {
    var v;
    function initialize(view) { BehaviorDelegate.initialize(); v=view; }
    function onSelect() { v.select(); return true; }
    function onMenu() { return v.toggleGps(); }
    function onBack() { return v.back(); }
}

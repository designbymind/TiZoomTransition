const Zoom = require('ti.zoomtransition');
const { sourceView, navigation, style, backdropOptions = {}, onClose } = $.args;
$.window.extendSafeArea = navigation ? true : false;
$.window.extendEdges = navigation ? [Ti.UI.EXTEND_EDGE_TOP, Ti.UI.EXTEND_EDGE_BOTTOM] : [];
$.window.backgroundColor = navigation ? 'transparent' : Ti.UI.fetchSemanticColor('demoBackground');
let destination = navigation ? Ti.UI.createNavigationWindow({ window: $.window, backgroundColor: Ti.UI.fetchSemanticColor('demoBackground') }) : $.window;

const flip = style === 'flip';
$.window.title = (flip ? 'Flip ' : 'Zoom ') + (navigation ? 'NavigationWindow' : 'Window');
if (flip) {
	if (navigation) {
		destination.borderRadius = 31.5;
	} else {
		$.window.borderRadius = 31.5;
	}
}
$.doneButton.accessibilityLabel = flip ? 'Close flip window' : 'Close zoom window';
$.doneButton.visible = !navigation;
if (navigation) {
	$.places.top = 0;
} else {
	$.doneButton.top = Ti.UI.statusBarHeight;
	$.places.top = 0;
}
$.places.setData(
	Array.from({ length: 24 }, (_, index) =>
		$.createStyle({
			apiName: 'TableViewRow',
			classes: ['demoRow'],
			title: 'Place ' + (index + 1)
		})
	)
);

exports.open = function open() {
	destination.addEventListener('close', closed);
	const options = { sourceView, scrollView: $.places, fullScreen: true };
	if (flip) Object.assign(options, { style }, backdropOptions);
	Zoom.prepareWindow(destination, options);
	destination.open({ modal: true, animated: true }).catch((error) => {
		cleanup();
		Ti.API.error(error);
	});
};

function done() {
	destination?.close({ animated: true });
}

/** @param {Object} event Close event for the prepared destination. */
function closed(event) {
	if (event.source === destination) cleanup();
}

function cleanup() {
	if (!destination) return;
	destination.removeEventListener('close', closed);
	Zoom.clearWindow(destination);
	destination = null;
	$.doneButton.removeEventListener('click', done);
	$.navDone.removeEventListener('click', done);
	$.destroy();
	onClose();
}

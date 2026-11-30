const Zoom = require('ti.zoomtransition');
const backdropModes = ['Dimming', 'Blur'];
let detail;
let overlay;
let backdropMode = 'Blur';
let backdropPicker;

function openZoomWindow() {
	openWindow($.windowSource, false);
}
function openZoomNavigation() {
	openWindow($.navigationSource, true);
}
function openFlipWindow() {
	openWindow($.flipWindowSource, false, 'flip');
}
function openFlipNavigation() {
	openWindow($.flipNavigationSource, true, 'flip');
}
function openFlipOverlay() {
	openOverlay($.flipSource, 'flip');
}
function openZoomOverlay() {
	openOverlay($.zoomSource, 'zoom');
}

function chooseBackdrop() {
	closeBackdropPicker();
	const cancel = backdropModes.length;
	const dialog = Ti.UI.createOptionDialog({
		title: 'Transition backdrop',
		message: 'Current style: ' + backdropMode,
		options: [...backdropModes, 'Cancel'],
		cancel
	});
	const onChoice = (event) => {
		dialog.removeEventListener('click', onChoice);
		backdropPicker = null;
		if (event.index >= 0 && event.index < cancel) {
			backdropMode = backdropModes[event.index];
			$.backdropButton.accessibilityLabel = 'Transition backdrop: ' + backdropMode;
		}
	};
	backdropPicker = { dialog, onChoice };
	dialog.addEventListener('click', onChoice);
	dialog.show({ view: $.backdropButton });
}

function closeBackdropPicker() {
	if (!backdropPicker) return;
	const { dialog, onChoice } = backdropPicker;
	backdropPicker = null;
	dialog.removeEventListener('click', onChoice);
	dialog.hide();
}

function getBackdropOptions() {
	return backdropMode === 'Blur'
		? { dimmingOpacity: 0, blurBackdrop: true, blurBackdropStyle: 'system-ultra-thin-material' }
		: { dimmingOpacity: 0.4, blurBackdrop: false };
}

/** @param {Ti.UI.View} sourceView Source card. @param {boolean} navigation Whether to wrap the detail in a NavigationWindow. @param {string} [style] Window transition style. */
function openWindow(sourceView, navigation, style) {
	if (detail || overlay) return;
	detail = Alloy.createController('windowDetail', {
		sourceView,
		navigation,
		style,
		backdropOptions: getBackdropOptions(),
		onClose: () => {
			detail = null;
		}
	});
	detail.open();
}

/** @param {Ti.UI.View} sourceView Source card. @param {string} style Overlay animation. */
function openOverlay(sourceView, style) {
	if (detail || overlay) return;
	overlay = Alloy.createController('overlayDetail', {
		title: style === 'flip' ? 'Flip overlay' : 'Zoom overlay',
		onDone: () => Zoom.dismissOverlay()
	});
	const options = Object.assign({ sourceView, contentView: overlay.getView(), style }, getBackdropOptions());
	if (!Zoom.presentOverlay(options)) releaseOverlay();
}

function releaseOverlay() {
	if (!overlay) return;
	overlay.dispose();
	overlay = null;
}

/** @param {Object} event Navigation close event. */
function onClosed(event) {
	if (event.source !== $.navigation) return;
	closeBackdropPicker();
	Zoom.removeEventListener('overlayclose', releaseOverlay);
	if (overlay) {
		Zoom.dismissOverlay({ animated: false });
		releaseOverlay();
	}
	$.navigation.removeEventListener('close', onClosed);

	$.backdropButton.removeEventListener('click', chooseBackdrop);
	$.windowSource.removeEventListener('click', openZoomWindow);
	$.navigationSource.removeEventListener('click', openZoomNavigation);
	$.flipWindowSource.removeEventListener('click', openFlipWindow);
	$.flipNavigationSource.removeEventListener('click', openFlipNavigation);
	$.flipSource.removeEventListener('click', openFlipOverlay);
	$.zoomSource.removeEventListener('click', openZoomOverlay);
	$.destroy();
}

Zoom.addEventListener('overlayclose', releaseOverlay);
$.navigation.open();

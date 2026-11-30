const { title, onDone } = $.args;
$.title.text = title;
$.entries.setData(
	Array.from({ length: 24 }, (_, index) => $.createStyle({
		apiName: 'TableViewRow', classes: ['demoRow'], title: 'Activity ' + (index + 1)
	}))
);

function done() {
	onDone();
}

exports.dispose = function dispose() {
	$.doneButton.removeEventListener('click', done);
	$.destroy();
};

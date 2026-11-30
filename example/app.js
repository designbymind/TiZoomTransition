const Zoom = require('ti.zoomtransition');

const rootWindow = Ti.UI.createWindow({
  backgroundColor: '#f5f4f8',
  title: 'Zoom Transition'
});

const sourceView = Ti.UI.createView({
  top: 110,
  width: 190,
  height: 190,
  borderRadius: 22,
  backgroundColor: '#6757d9'
});

sourceView.add(Ti.UI.createLabel({
  text: 'ALBUM',
  color: '#ffffff',
  font: { fontSize: 24, fontWeight: 'bold' }
}));

rootWindow.add(sourceView);
rootWindow.add(Ti.UI.createLabel({
  top: 325,
  left: 24,
  right: 24,
  textAlign: Ti.UI.TEXT_ALIGNMENT_CENTER,
  color: '#24232a',
  text: Zoom.isSupported()
    ? 'Tap the album. Use the switch in the detail view to enable or disable interactive dismissal at runtime.'
    : 'This example requires iOS 18 or later.'
}));

function openAlbum() {
  if (!Zoom.isSupported()) {
    return;
  }

  const detailWindow = Ti.UI.createWindow({
    backgroundColor: '#11131a',
    modal: true,
    modalStyle: Ti.UI.iOS.MODAL_PRESENTATION_FULLSCREEN,
    navBarHidden: true
  });

  const headerView = Ti.UI.createView({
    height: 440,
    backgroundColor: '#11131a'
  });

  const artwork = Ti.UI.createView({
    top: 54,
    width: 260,
    height: 260,
    borderRadius: 28,
    backgroundColor: '#6757d9'
  });

  artwork.add(Ti.UI.createLabel({
    text: 'ALBUM',
    color: '#ffffff',
    font: { fontSize: 32, fontWeight: 'bold' }
  }));

  const closeButton = Ti.UI.createButton({
    top: 326,
    width: 120,
    height: 44,
    title: 'Close'
  });

  const interactiveDismissLabel = Ti.UI.createLabel({
    top: 388,
    left: 24,
    color: '#ffffff',
    text: 'Interactive dismissal'
  });

  const interactiveDismissSwitch = Ti.UI.createSwitch({
    top: 380,
    right: 24,
    value: true
  });

  headerView.add(artwork);
  headerView.add(closeButton);
  headerView.add(interactiveDismissLabel);
  headerView.add(interactiveDismissSwitch);

  const rows = Array.from({ length: 24 }, (_, index) => Ti.UI.createTableViewRow({
    height: 58,
    title: `${index + 1}. Example Track`,
    color: '#ffffff',
    backgroundColor: '#171a23'
  }));

  const tableView = Ti.UI.createTableView({
    backgroundColor: '#11131a',
    separatorColor: '#343743',
    headerView,
    data: rows
  });

  detailWindow.add(tableView);

  const appearanceChanged = event => {
    interactiveDismissLabel.text = 'Interactive dismissal · ' + event.theme;
    Ti.API.info('Zoom destination appearance: ' + event.theme);
  };
  detailWindow.addEventListener('appearancechange', appearanceChanged);
  Zoom.prepareWindow(detailWindow, {
    sourceView,
    scrollView: tableView,
    fullScreen: true,
    observeAppearance: true,
    interactiveDismiss: true,
    onlyWhenScrollAtTop: true,
    preferDismissAtTop: true
  });

  const closeDetail = () => detailWindow.close({ animated: true });
  const updateInteractiveDismiss = event => {
    Zoom.setInteractiveDismiss(detailWindow, event.value);
  };

  closeButton.addEventListener('click', closeDetail);
  interactiveDismissSwitch.addEventListener('change', updateInteractiveDismiss);

  detailWindow.addEventListener('close', () => {
    detailWindow.removeEventListener('appearancechange', appearanceChanged);
    closeButton.removeEventListener('click', closeDetail);
    interactiveDismissSwitch.removeEventListener('change', updateInteractiveDismiss);
    Zoom.clearWindow(detailWindow);
  });

  detailWindow.open({ animated: true });
}

sourceView.addEventListener('click', openAlbum);
const overlaySource = Ti.UI.createButton({ title: 'Flip into a floating view', top: 405, height: 44 });
rootWindow.add(overlaySource);
overlaySource.addEventListener('click', () => {
  const detail = Ti.UI.createView({ width: Ti.UI.FILL, height: Ti.UI.FILL });
  const done = Ti.UI.createButton({ title: 'Done', top: 12 });
  detail.add(done);
  detail.add(Ti.UI.createLabel({ text: 'Tap the backdrop or pull down to dismiss.', left: 24, right: 24, textAlign: Ti.UI.TEXT_ALIGNMENT_CENTER }));
  done.addEventListener('click', () => Zoom.dismissOverlay());
  Zoom.presentOverlay({
    sourceView: overlaySource,
    contentView: detail,
    style: 'flip',
    dimmingOpacity: 0,
    blurBackdrop: true,
    blurBackdropStyle: 'system-ultra-thin-material'
  });
});
rootWindow.open();

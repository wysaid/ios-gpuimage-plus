//
//  ImageDeformViewController.m
//  cgeDemo
//
//  Created on 2024-11-28
//  Description: Demo view controller for image deformation/liquify feature
//

#import "ImageDeformViewController.h"
#import "cgeDeformFilterWrapper.h"
#import "cgeImageViewHandler.h"
#import "cgeUtilFunctions.h"
#import "demoUtils.h"
#import "cgeImageHandlerIOS.h"
#import "cgeSharedGLContext.h"
#include "cgeTextureUtils.h"
#import <Photos/Photos.h>
using namespace CGE;
#include "cgeMultipleEffects.h"

// Constants for deform parameters
static const CGFloat kDefaultTouchRadius = 100.0f;
static const CGFloat kDefaultTouchIntensity = 0.15f;
static const CGFloat kRadiusIncrement = 20.0f;
static const CGFloat kMinRadius = 20.0f;
static const CGFloat kMaxRadius = 400.0f;
static const CGFloat kIntensityIncrement = 0.05f;
static const CGFloat kMinIntensity = 0.02f;
static const CGFloat kMaxIntensity = 0.9f;
static const CGFloat kMaxImageDimension = 2048.0f;
static const CGFloat kMaxProcessingDimension = 1280.0f;
static const int kDefaultUndoSteps = 200;

typedef NS_ENUM(NSInteger, DeformMode) {
    DeformModeRestore,
    DeformModeForward,
    DeformModeBloat,
    DeformModeWrinkle
};

@interface ImageDeformViewController() <UINavigationControllerDelegate, UIImagePickerControllerDelegate, GLKViewDelegate>
{
    CGEImageHandlerIOS* _imageHandler;
    CGEDeformFilterWrapper* _deformWrapper;
    DeformMode _deformMode;
    CGFloat _touchRadius;
    CGFloat _touchIntensity;
    CGPoint _lastTouchPoint;
    BOOL _isMoving;
    BOOL _hasMotion;
    BOOL _showMesh;
    BOOL _restoreSliderPending;
}

@property (nonatomic, strong) GLKView* glkView;
@property (nonatomic, strong) CGESharedGLContext* sharedContext;
@property (nonatomic, strong) UISlider* restoreSlider;
@property (nonatomic, strong) UIScrollView* buttonScrollView;
@property (nonatomic, strong) UIImage* currentImage;
@property (nonatomic) CGRect viewArea;
@property (nonatomic) CGSize imageSize;

@end

@implementation ImageDeformViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = [UIColor whiteColor];

    // Default values
    _deformMode = DeformModeForward;
    _touchRadius = kDefaultTouchRadius;
    _touchIntensity = kDefaultTouchIntensity;
    _showMesh = NO;
    _isMoving = NO;
    _hasMotion = NO;

    // Setup shared context
    _sharedContext = [CGESharedGLContext createGlobalSharedContext];

    // Setup UI
    [self setupUI];

    // Load default image
    UIImage* defaultImage = [UIImage imageNamed:@"test2.jpg"];
    if (defaultImage) {
        [self setImage:defaultImage];
    }
}

- (void)setupUI {
    CGRect screenRect = [[UIScreen mainScreen] bounds];

    // Quit button
    UIButton* quitBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [quitBtn setTitle:@"Quit" forState:UIControlStateNormal];
    [quitBtn setFrame:CGRectMake(20, 50, 50, 30)];
    [quitBtn addTarget:self action:@selector(quitBtnClicked:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:quitBtn];

    // Restore slider
    _restoreSlider = [[UISlider alloc] initWithFrame:CGRectMake(20, 90, screenRect.size.width - 40, 30)];
    _restoreSlider.minimumValue = 0.0f;
    _restoreSlider.maximumValue = 1.0f;
    _restoreSlider.value = 0.0f;
    [_restoreSlider addTarget:self action:@selector(restoreSliderChanged:) forControlEvents:UIControlEventValueChanged];
    [_restoreSlider addTarget:self action:@selector(restoreSliderEnded:)
             forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self.view addSubview:_restoreSlider];

    // GLKView for rendering
    CGFloat glkViewY = 130;
    CGFloat buttonScrollHeight = 60;
    CGFloat glkViewHeight = screenRect.size.height - glkViewY - buttonScrollHeight - 20;

    _glkView = [[GLKView alloc] initWithFrame:CGRectMake(0, glkViewY, screenRect.size.width, glkViewHeight)];
    [_glkView setDrawableColorFormat:GLKViewDrawableColorFormatRGBA8888];
    [_glkView setContext:[[CGESharedGLContext globalGLContext] context]];
    _glkView.delegate = self;
    [_glkView setEnableSetNeedsDisplay:NO];
    [_glkView setBackgroundColor:[UIColor blackColor]];
    [self.view addSubview:_glkView];

    // Add touch gesture to GLKView
    UIPanGestureRecognizer* panGesture = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePanGesture:)];
    [_glkView addGestureRecognizer:panGesture];

    // Button scroll view at the bottom
    _buttonScrollView = [[UIScrollView alloc] initWithFrame:CGRectMake(0, screenRect.size.height - buttonScrollHeight - 10, screenRect.size.width, buttonScrollHeight)];
    _buttonScrollView.showsHorizontalScrollIndicator = YES;
    [self.view addSubview:_buttonScrollView];

    // Create buttons
    NSArray* buttonTitles = @[@"Gallery", @"Save", @"Restore", @"Forward", @"RestoreMode", @"Bloat", @"Wrinkle", @"Undo", @"Redo", @"R+", @"R-", @"I+", @"I-", @"Mesh"];
    NSArray* buttonSelectors = @[@"galleryBtnClicked:", @"saveBtnClicked:", @"restoreBtnClicked:", @"forwardModeBtnClicked:", @"restoreModeBtnClicked:", @"bloatModeBtnClicked:", @"wrinkleModeBtnClicked:", @"undoBtnClicked:", @"redoBtnClicked:", @"radiusIncClicked:", @"radiusDecClicked:", @"intensityIncClicked:", @"intensityDecClicked:", @"showMeshBtnClicked:"];

    CGFloat buttonWidth = 80;
    CGFloat buttonHeight = 40;
    CGFloat xOffset = 10;

    for (NSUInteger i = 0; i < buttonTitles.count; i++) {
        UIButton* btn = [UIButton buttonWithType:UIButtonTypeSystem];
        [btn setTitle:buttonTitles[i] forState:UIControlStateNormal];
        [btn setFrame:CGRectMake(xOffset, 10, buttonWidth, buttonHeight)];
        [btn.layer setBorderColor:[UIColor blueColor].CGColor];
        [btn.layer setBorderWidth:1.0f];
        [btn.layer setCornerRadius:8.0f];
        [btn addTarget:self action:NSSelectorFromString(buttonSelectors[i]) forControlEvents:UIControlEventTouchUpInside];
        [_buttonScrollView addSubview:btn];
        xOffset += buttonWidth + 10;
    }

    _buttonScrollView.contentSize = CGSizeMake(xOffset, buttonHeight);
}

- (void)setImage:(UIImage*)image {
    if (!image.CGImage || image.size.width <= 0 || image.size.height <= 0) {
        [self showToast:@"Unable to load image"];
        return;
    }

    __block BOOL replaced = NO;
    [_sharedContext syncProcessingQueue:^{
        [_sharedContext makeCurrent];
        CGEImageHandlerIOS* replacement = new CGEImageHandlerIOS();
        if (!replacement->initWithUIImage(image, true, true)) {
            delete replacement;
            return;
        }
        TextureDrawer* drawer = replacement->getResultDrawer();
        if (!drawer) {
            delete replacement;
            return;
        }
        drawer->setFlipScale(1.0f, -1.0f);

        int w = (int)image.size.width;
        int h = (int)image.size.height;
        float scaling = MIN(kMaxProcessingDimension / w, kMaxProcessingDimension / h);
        if (scaling < 1.0f) {
            w = (int)(w * scaling);
            h = (int)(h * scaling);
        }
        CGEDeformFilterWrapper* wrapper = [CGEDeformFilterWrapper createWithWidth:w height:h stride:10.0f];
        if (!wrapper) {
            delete replacement;
            return;
        }
        [wrapper setUndoSteps:kDefaultUndoSteps];
        [wrapper pushDeformStep];
        [wrapper showMesh:_showMesh];
        replacement->addImageFilter((CGEImageFilterInterface*)[wrapper nativeAddress]);
        replacement->processingFilters();

        // Only invalidate the currently displayed filter once its replacement is ready.
        [_deformWrapper releaseWithDeleteNativeFilter:NO];
        delete _imageHandler;
        _deformWrapper = wrapper;
        _imageHandler = replacement;
        replaced = YES;
    }];
    if (!replaced) {
        [self showToast:@"Unable to load image"];
        return;
    }
    _currentImage = image;
    _imageSize = image.size;
    _restoreSliderPending = NO;
    [_restoreSlider setValue:0 animated:NO];
    [self updateViewArea];
    [self renderImage];
}

- (void)updateViewArea {
    float viewWidth = _glkView.frame.size.width * [UIScreen mainScreen].scale;
    float viewHeight = _glkView.frame.size.height * [UIScreen mainScreen].scale;

    float scaling = _imageSize.width / _imageSize.height;
    float viewRatio = viewWidth / viewHeight;
    float s = scaling / viewRatio;

    float w, h;
    if (s < 1.0) {
        w = viewHeight * scaling;
        h = viewHeight;
    } else {
        w = viewWidth;
        h = viewWidth / scaling;
    }

    _viewArea = CGRectMake((viewWidth - w) / 2, (viewHeight - h) / 2, w, h);
}

- (void)renderImage {
    if (_imageHandler != nullptr) [_glkView display];
}

- (void)glkView:(GLKView*)view drawInRect:(CGRect)rect {
    [view bindDrawable];
    glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
    glClear(GL_COLOR_BUFFER_BIT);
    if (_imageHandler && _imageHandler->getTargetTextureID()) {
        glViewport(_viewArea.origin.x, _viewArea.origin.y, _viewArea.size.width, _viewArea.size.height);
        _imageHandler->drawResult();
    }
}

- (CGPoint)convertTouchPointToImageCoordinates:(CGPoint)touchPoint {
    float scale = [UIScreen mainScreen].scale;
    float viewHeight = _glkView.frame.size.height * scale;

    // The result drawer flips Y, so texture coordinates increase top-to-bottom.
    float x = touchPoint.x * scale - _viewArea.origin.x;
    float topInset = viewHeight - CGRectGetMaxY(_viewArea);
    float y = touchPoint.y * scale - topInset;

    return CGPointMake(x, y);
}

#pragma mark - Touch Handling

- (void)handlePanGesture:(UIPanGestureRecognizer*)gesture {
    if (_deformWrapper == nil) return;

    CGPoint touchPoint = [gesture locationInView:_glkView];
    CGPoint imagePoint = [self convertTouchPointToImageCoordinates:touchPoint];

    float w = _viewArea.size.width;
    float h = _viewArea.size.height;

    switch (gesture.state) {
        case UIGestureRecognizerStateBegan:
            _isMoving = YES;
            _lastTouchPoint = imagePoint;
            _hasMotion = NO;
            [self restoreSliderEnded:_restoreSlider];
            break;

        case UIGestureRecognizerStateChanged: {
            if (_restoreSlider.value != 0) {
                [_restoreSlider setValue:0 animated:NO];
            }

            [_sharedContext syncProcessingQueue:^{
                [_sharedContext makeCurrent];

                switch (_deformMode) {
                    case DeformModeRestore:
                        [_deformWrapper restoreWithPointX:imagePoint.x y:imagePoint.y width:w height:h radius:_touchRadius intensity:_touchIntensity];
                        break;
                    case DeformModeForward:
                        [_deformWrapper forwardDeformWithStartX:_lastTouchPoint.x startY:_lastTouchPoint.y endX:imagePoint.x endY:imagePoint.y width:w height:h radius:_touchRadius intensity:_touchIntensity];
                        break;
                    case DeformModeBloat:
                        [_deformWrapper bloatDeformWithX:imagePoint.x y:imagePoint.y width:w height:h radius:_touchRadius intensity:_touchIntensity];
                        break;
                    case DeformModeWrinkle:
                        [_deformWrapper wrinkleDeformWithX:imagePoint.x y:imagePoint.y width:w height:h radius:_touchRadius intensity:_touchIntensity];
                        break;
                }

                _imageHandler->revertToKeptResult();
                _imageHandler->processingFilters();
                _hasMotion = YES;
            }];

            [self renderImage];
            _lastTouchPoint = imagePoint;
            break;
        }

        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
            _isMoving = NO;
            if (_hasMotion) {
                [_sharedContext syncProcessingQueue:^{
                    [_deformWrapper pushDeformStep];
                }];
                _hasMotion = NO;
            }
            break;

        default:
            break;
    }
}

#pragma mark - Button Actions

- (void)quitBtnClicked:(id)sender {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)restoreSliderChanged:(UISlider*)slider {
    if (_deformWrapper == nil) return;

    [_sharedContext syncProcessingQueue:^{
        [_sharedContext makeCurrent];
        [_deformWrapper restoreWithIntensity:slider.value];
        _imageHandler->revertToKeptResult();
        _imageHandler->processingFilters();
    }];

    _restoreSliderPending = YES;
    [self renderImage];
    // Accessibility and other non-tracking changes have no later touch-up event.
    if (!slider.tracking) [self restoreSliderEnded:slider];
}

- (void)restoreSliderEnded:(UISlider*)slider {
    if (!_restoreSliderPending || _deformWrapper == nil) return;
    [_sharedContext syncProcessingQueue:^{
        [_deformWrapper pushDeformStep];
    }];
    _restoreSliderPending = NO;
}

- (void)galleryBtnClicked:(id)sender {
    if (![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeSavedPhotosAlbum]) {
        [self showToast:@"Photo library unavailable"];
        return;
    }
    UIImagePickerController* picker = [[UIImagePickerController alloc] init];
    picker.sourceType = UIImagePickerControllerSourceTypeSavedPhotosAlbum;
    picker.delegate = self;
    picker.allowsEditing = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)saveBtnClicked:(id)sender {
    if (_imageHandler == nullptr) return;

    __block UIImage* resultImage = nil;
    [_sharedContext syncProcessingQueue:^{
        [_sharedContext makeCurrent];
        resultImage = _imageHandler->getResultUIImage();
    }];

    if (resultImage) {
        [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
            [PHAssetChangeRequest creationRequestForAssetFromImage:resultImage];
        } completionHandler:^(BOOL success, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self showToast:success ? @"Image saved!" : (error.localizedDescription ?: @"Save failed")];
            });
        }];
    }
}

- (void)restoreBtnClicked:(id)sender {
    if (_deformWrapper == nil) return;

    [_sharedContext syncProcessingQueue:^{
        [_sharedContext makeCurrent];
        [_deformWrapper restore];
        [_deformWrapper pushDeformStep];
        _imageHandler->revertToKeptResult();
        _imageHandler->processingFilters();
    }];

    _restoreSliderPending = NO;
    [_restoreSlider setValue:0 animated:NO];
    [self renderImage];
    [self showToast:@"Restored to original"];
}

- (void)forwardModeBtnClicked:(id)sender {
    _deformMode = DeformModeForward;
    [self showToast:@"Forward mode"];
}

- (void)restoreModeBtnClicked:(id)sender {
    _deformMode = DeformModeRestore;
    [self showToast:@"Restore mode"];
}

- (void)bloatModeBtnClicked:(id)sender {
    _deformMode = DeformModeBloat;
    [self showToast:@"Bloat mode"];
}

- (void)wrinkleModeBtnClicked:(id)sender {
    _deformMode = DeformModeWrinkle;
    [self showToast:@"Wrinkle mode"];
}

- (void)undoBtnClicked:(id)sender {
    if (_deformWrapper == nil) return;
    [self restoreSliderEnded:_restoreSlider];
    __block BOOL changed = NO;

    [_sharedContext syncProcessingQueue:^{
        [_sharedContext makeCurrent];
        changed = [_deformWrapper undo];
        if (changed) {
            _imageHandler->revertToKeptResult();
            _imageHandler->processingFilters();
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self showToast:@"Nothing to undo"];
            });
        }
    }];

    if (changed) [_restoreSlider setValue:0 animated:NO];
    [self renderImage];
}

- (void)redoBtnClicked:(id)sender {
    if (_deformWrapper == nil) return;
    [self restoreSliderEnded:_restoreSlider];
    __block BOOL changed = NO;

    [_sharedContext syncProcessingQueue:^{
        [_sharedContext makeCurrent];
        changed = [_deformWrapper redo];
        if (changed) {
            _imageHandler->revertToKeptResult();
            _imageHandler->processingFilters();
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self showToast:@"Nothing to redo"];
            });
        }
    }];

    if (changed) [_restoreSlider setValue:0 animated:NO];
    [self renderImage];
}

- (void)radiusIncClicked:(id)sender {
    _touchRadius += kRadiusIncrement;
    if (_touchRadius > kMaxRadius) _touchRadius = kMaxRadius;
    [self showToast:[NSString stringWithFormat:@"Radius: %.0f", _touchRadius]];
}

- (void)radiusDecClicked:(id)sender {
    _touchRadius -= kRadiusIncrement;
    if (_touchRadius < kMinRadius) _touchRadius = kMinRadius;
    [self showToast:[NSString stringWithFormat:@"Radius: %.0f", _touchRadius]];
}

- (void)intensityIncClicked:(id)sender {
    _touchIntensity += kIntensityIncrement;
    if (_touchIntensity > kMaxIntensity) _touchIntensity = kMaxIntensity;
    [self showToast:[NSString stringWithFormat:@"Intensity: %.2f", _touchIntensity]];
}

- (void)intensityDecClicked:(id)sender {
    _touchIntensity -= kIntensityIncrement;
    if (_touchIntensity < kMinIntensity) _touchIntensity = kMinIntensity;
    [self showToast:[NSString stringWithFormat:@"Intensity: %.2f", _touchIntensity]];
}

- (void)showMeshBtnClicked:(id)sender {
    if (_deformWrapper == nil || _imageHandler == nullptr) return;
    _showMesh = !_showMesh;

    [_sharedContext syncProcessingQueue:^{
        [_sharedContext makeCurrent];
        [_deformWrapper showMesh:_showMesh];
        _imageHandler->revertToKeptResult();
        _imageHandler->processingFilters();
    }];

    [self renderImage];
    [self showToast:_showMesh ? @"Mesh shown" : @"Mesh hidden"];
}

#pragma mark - UIImagePickerControllerDelegate

- (void)imagePickerController:(UIImagePickerController*)picker didFinishPickingMediaWithInfo:(NSDictionary*)info {
    UIImage* image = [info objectForKey:UIImagePickerControllerOriginalImage];

    if (image) {
        // Scale down if needed
        int w = (int)image.size.width;
        int h = (int)image.size.height;
        float s = MAX(w / kMaxImageDimension, h / kMaxImageDimension);

        if (s > 1.0f) {
            w = (int)(w / s);
            h = (int)(h / s);
            image = [self scaleImage:image toSize:CGSizeMake(w, h)];
        }
    }

    [picker dismissViewControllerAnimated:YES completion:^{
        [self setImage:image];
    }];
}

- (UIImage*)scaleImage:(UIImage*)image toSize:(CGSize)size {
    UIGraphicsBeginImageContextWithOptions(size, NO, 1.0);
    [image drawInRect:CGRectMake(0, 0, size.width, size.height)];
    UIImage* scaledImage = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return scaledImage;
}

#pragma mark - Helper Methods

- (void)showToast:(NSString*)message {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:nil message:message preferredStyle:UIAlertControllerStyleAlert];
    [self presentViewController:alert animated:YES completion:nil];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [alert dismissViewControllerAnimated:YES completion:nil];
    });
}

- (void)dealloc {
    if (_deformWrapper != nil) {
        [_deformWrapper releaseWithDeleteNativeFilter:NO];
        _deformWrapper = nil;
    }
    if (_imageHandler != nullptr) {
        [_sharedContext syncProcessingQueue:^{
            [_sharedContext makeCurrent];
            delete _imageHandler;
            _imageHandler = nullptr;
        }];
    }

}

@end

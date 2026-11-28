#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <CommonCrypto/CommonDigest.h>
#import "SandboxEscape.h"

@interface ViewController : UIViewController <UIDocumentPickerDelegate>
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UITextView *logView;
@property (nonatomic, strong) UIButton *btnDetect;
@property (nonatomic, strong) UIButton *btnPick;
@property (nonatomic, strong) UIButton *btnImport;
@property (nonatomic, copy) NSString *pakPath;
@property (nonatomic, copy) NSString *paksDir;
@end

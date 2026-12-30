#import "film_reader.h"
#import <AVFoundation/AVAsset.h>
#import <AVFoundation/AVAssetReader.h>
#import <AVFoundation/AVAssetReaderOutput.h>
#import <AVFoundation/AVAssetTrack.h>
#import <AVFoundation/AVMediaFormat.h>
#import <CoreMedia/CMSampleBuffer.h>
#import <CoreVideo/CVPixelBuffer.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>

static int stop(int number, NSString *why) {
  fprintf(stderr, "film: %s, after %d frames\n", why.UTF8String, number);
  return -1;
}

int film_read(const char *path, int (^each)(const FilmFrame *frame)) {
  @autoreleasepool {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:@(path)] options:nil];
    __block AVAssetTrack *track = nil;
    dispatch_semaphore_t loaded = dispatch_semaphore_create(0);
    [asset loadTracksWithMediaType:AVMediaTypeVideo
                 completionHandler:^(NSArray<AVAssetTrack *> *tracks, NSError *error) {
                   track = tracks.firstObject;
                   dispatch_semaphore_signal(loaded);
                 }];
    dispatch_semaphore_wait(loaded, DISPATCH_TIME_FOREVER);
    if (!track) return stop(0, @"no video track");
    NSError *error = nil;
    AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:asset error:&error];
    if (!reader) return stop(0, [NSString stringWithFormat:@"no reader: %@", error]);
    AVAssetReaderTrackOutput *output = [AVAssetReaderTrackOutput
        assetReaderTrackOutputWithTrack:track
                         outputSettings:@{(id)kCVPixelBufferPixelFormatTypeKey : @(kCVPixelFormatType_32BGRA)}];
    [reader addOutput:output];
    if (![reader startReading]) return stop(0, [NSString stringWithFormat:@"cannot read: %@", reader.error]);
    int number = 0, go = 1;
    CMSampleBufferRef sample;
    while (go && (sample = [output copyNextSampleBuffer])) {
      CVPixelBufferRef image = CMSampleBufferGetImageBuffer(sample);
      if (image && CVPixelBufferLockBaseAddress(image, kCVPixelBufferLock_ReadOnly) == kCVReturnSuccess) {
        FilmFrame frame = {number,
                           CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample)),
                           CVPixelBufferGetBaseAddress(image),
                           CVPixelBufferGetBytesPerRow(image),
                           CVPixelBufferGetWidth(image),
                           CVPixelBufferGetHeight(image)};
        go = each(&frame);
        number++;
        CVPixelBufferUnlockBaseAddress(image, kCVPixelBufferLock_ReadOnly);
      }
      CFRelease(sample);
    }
    if (go && reader.status != AVAssetReaderStatusCompleted)
      return stop(number, [NSString stringWithFormat:@"the read ended early: %@", reader.error]);
    return number;
  }
}

int film_save(const FilmFrame *frame, const char *path) {
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef context = CGBitmapContextCreate((void *)frame->pixels, frame->width, frame->height, 8, frame->row, space,
                                               (CGBitmapInfo)kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
  CGImageRef image = context ? CGBitmapContextCreateImage(context) : NULL;
  NSURL *url = [NSURL fileURLWithPath:@(path)];
  CGImageDestinationRef file = CGImageDestinationCreateWithURL((__bridge CFURLRef)url, CFSTR("public.png"), 1, NULL);
  int saved = 0;
  if (image && file) {
    CGImageDestinationAddImage(file, image, NULL);
    saved = CGImageDestinationFinalize(file) ? 1 : 0;
  }
  if (file) CFRelease(file);
  CGImageRelease(image);
  CGContextRelease(context);
  CGColorSpaceRelease(space);
  return saved;
}

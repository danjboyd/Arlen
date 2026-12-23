#import <Foundation/Foundation.h>
#import <XCTest/XCTest.h>

#import "ALNApplication.h"
#import "ALNEventStream.h"
#import "ALNHTTPServer.h"

#if !defined(_WIN32)
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

// A live session's loop frees each event once it's sent, not when the client disconnects.

@interface ALNHTTPServer (LiveSessionLoopPoolTests)
- (void)runSSEStreamSession:(id)session
               subscription:(ALNEventStreamBrokerSubscription *)subscription
                   streamID:(NSString *)streamID
             requestContext:(ALNEventStreamRequestContext *)requestContext;
- (void)runWebSocketStreamSender:(id)session;
@end

@protocol LiveSessionLoopPoolSession <ALNEventStreamLiveSubscriber>
- (instancetype)initWithClientFd:(int)clientFd;
@end

@interface LiveSessionLoopPoolTests : XCTestCase
@end

@implementation LiveSessionLoopPoolTests

// Reads from fd until `text` arrives, for up to 5 seconds.
- (BOOL)readFrom:(int)fd until:(NSString *)text {
  NSMutableData *seen = [NSMutableData data];
  NSData *wanted = [text dataUsingEncoding:NSUTF8StringEncoding];
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5];
  while ([deadline timeIntervalSinceNow] > 0) {
    char buffer[4096];
    ssize_t count = recv(fd, buffer, sizeof(buffer), 0);
    if (count > 0) [seen appendBytes:buffer length:(NSUInteger)count];
    if (count == 0) return NO;
    if ([seen rangeOfData:wanted options:0 range:NSMakeRange(0, seen.length)].location != NSNotFound) return YES;
  }
  return NO;
}

- (void)checkSessionClass:(NSString *)className run:(void (^)(ALNHTTPServer *server, id session))run {
  int fds[2];
  XCTAssertEqual(socketpair(AF_UNIX, SOCK_STREAM, 0, fds), 0);
  struct timeval timeout = {.tv_sec = 0, .tv_usec = 200000};
  setsockopt(fds[1], SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));

  ALNHTTPServer *server = [[ALNHTTPServer alloc] initWithApplication:[[ALNApplication alloc] initWithConfig:@{}]
                                                          publicRoot:@"."];
  id<LiveSessionLoopPoolSession> session = [[NSClassFromString(className) alloc] initWithClientFd:fds[0]];
  XCTAssertNotNil(session);
  dispatch_semaphore_t finished = dispatch_semaphore_create(0);
  NSThread *thread = [[NSThread alloc] initWithBlock:^{
    @autoreleasepool { run(server, session); }
    dispatch_semaphore_signal(finished);
  }];
  [thread start];

  __weak NSMutableString *sent = nil;
  @autoreleasepool {
    NSMutableString *text = [NSMutableString stringWithFormat:@"first event %@", NSUUID.UUID.UUIDString];
    sent = text;
    ALNEventEnvelope *event = [[ALNEventEnvelope alloc] initWithStreamID:@"s" sequence:1 eventID:@"e1" eventType:@"test"
                                                              occurredAt:@"" payload:@{@"text": text} idempotencyKey:nil
                                                                   actor:nil metadata:nil];
    [session receiveCommittedEvent:event onStream:@"s"];
    XCTAssertTrue([self readFrom:fds[1] until:@"first event"]);
  }
  // The client is still connected and the loop still running.
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5];
  BOOL freed = NO;
  while (!freed && [deadline timeIntervalSinceNow] > 0) {
    @autoreleasepool { freed = (sent == nil); }
    if (!freed) [NSThread sleepForTimeInterval:0.02];
  }
  XCTAssertTrue(freed, @"%@ kept a sent event while its client stayed connected", className);
  XCTAssertNotEqual(dispatch_semaphore_wait(finished, DISPATCH_TIME_NOW), 0L, @"The session ended early");

  [server requestStop];
  XCTAssertEqual(dispatch_semaphore_wait(finished, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)), 0L);
  close(fds[0]);
  close(fds[1]);
}

- (void)testAnSSESessionFreesEachEventOnceItIsSent {
  [self checkSessionClass:@"ALNSSEClientSession" run:^(ALNHTTPServer *server, id session) {
    [server runSSEStreamSession:session subscription:nil streamID:@"s" requestContext:nil];
  }];
}

- (void)testAWebSocketSessionFreesEachEventOnceItIsSent {
  [self checkSessionClass:@"ALNWebSocketClientSession" run:^(ALNHTTPServer *server, id session) {
    [server runWebSocketStreamSender:session];
  }];
}

@end
#endif

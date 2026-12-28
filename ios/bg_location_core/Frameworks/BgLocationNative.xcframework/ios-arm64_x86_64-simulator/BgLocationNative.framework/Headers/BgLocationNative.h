#import <Foundation/Foundation.h>

/// The background location engine, as the Flutter plugin uses it. It starts by itself with the app; see `BGLAutoStart`.
///
/// Written by hand from `BGLEngine.swift`; the build script fails when a method here is not in the engine.
__attribute__((objc_subclassing_restricted))
@interface BGLEngine : NSObject

@property (nonatomic, class, readonly, strong) BGLEngine * _Nonnull shared;
@property (nonatomic, class, readonly, copy) NSString * _Nonnull coreVersion;

/// Every event as a dictionary with a `type`, on the engine's own queues. `nil` stops them.
- (void)setEventHandler:(void (^ _Nullable)(NSDictionary<NSString *, id> * _Nonnull))handler;

- (BOOL)configure:(NSDictionary<NSString *, id> * _Nullable)settings error:(NSError * _Nullable * _Nullable)error;
- (BOOL)startAndReturnError:(NSError * _Nullable * _Nullable)error;
- (BOOL)stopAndReturnError:(NSError * _Nullable * _Nullable)error;
@property (nonatomic, readonly) BOOL isEnabled;
@property (nonatomic, readonly, copy) NSString * _Nonnull state;

- (BOOL)setConfig:(NSDictionary<NSString *, id> * _Nonnull)partial error:(NSError * _Nullable * _Nullable)error;
- (BOOL)resetConfigAndReturnError:(NSError * _Nullable * _Nullable)error;
- (NSDictionary<NSString *, id> * _Nonnull)config;
- (BOOL)setAuthTokensWithAccessToken:(NSString * _Nullable)accessToken refreshToken:(NSString * _Nullable)refreshToken error:(NSError * _Nullable * _Nullable)error;

- (BOOL)syncAndReturnError:(NSError * _Nullable * _Nullable)error;
- (NSNumber * _Nullable)retryFailedUploadsAndReturnError:(NSError * _Nullable * _Nullable)error;
- (NSArray<NSDictionary<NSString *, id> *> * _Nullable)locationsWithLimit:(NSInteger)limit offset:(NSInteger)offset error:(NSError * _Nullable * _Nullable)error;
@property (nonatomic, readonly) NSInteger count;
- (NSNumber * _Nullable)destroyLocationsAndReturnError:(NSError * _Nullable * _Nullable)error;
@property (nonatomic, readonly) double odometer;
- (BOOL)resetOdometerAndReturnError:(NSError * _Nullable * _Nullable)error;
@property (nonatomic, readonly, copy) NSArray<NSNumber *> * _Nullable stationaryAnchor;
@property (nonatomic, readonly) BOOL hasReducedAccuracy;
@property (nonatomic, readonly) BOOL isBackgroundRefreshAvailable;

- (nonnull instancetype)init NS_UNAVAILABLE;

@end

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// Nếu bạn đang dùng Logos thì có thể thêm:
#import <substrate.h>   // hoặc logos header nếu cần

// ====================== HÀM DỊCH ======================
static void THTMTranslateText(NSString *source, void (^completion)(NSString *)) {
    if (!completion) return;
    
    // Helper luôn gọi completion trên main queue
    void (^safeCompletion)(NSString *) = ^(NSString *result) {
        if ([NSThread isMainThread]) {
            completion(result);
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(result);
            });
        }
    };
    
    if (!gEnabled || !gAPIKey.length || !THTMIsValidText(source)) {
        safeCompletion(nil);
        return;
    }
    
    NSString *cacheKey = THTMCacheKey(source);
    NSString *cached = [gCache objectForKey:cacheKey];
    if (cached.length) {
        safeCompletion(cached);
        return;
    }

    NSString *baseURL = @"https://translation.googleapis.com/language/translate/v2";
    NSString *urlString = [NSString stringWithFormat:@"%@?key=%@", baseURL, gAPIKey];
    NSURL *url = [NSURL URLWithString:urlString];
    
    if (!url) {
        THTMLog(@"❌ URL không hợp lệ");
        safeCompletion(nil);
        return;
    }

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/json; charset=utf-8" forHTTPHeaderField:@"Content-Type"];
    
    NSDictionary *bodyDict = @{
        @"q": source,
        @"target": gTargetLanguage,
        @"format": @"text"
    };
    
    NSError *jsonError = nil;
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:bodyDict options:0 error:&jsonError];
    
    if (jsonError) {
        THTMLog(@"❌ Lỗi tạo JSON: %@", jsonError.localizedDescription);
        safeCompletion(nil);
        return;
    }

    THTMLog(@"📤 Đang dịch: '%@'", source.length > 50 ? [[source substringToIndex:50] stringByAppendingString:@"..."] : source);
    
    [[[gSession dataTaskWithRequest:request completionHandler:^(NSData *data, NSHTTPURLResponse *response, NSError *error) {
        if (error) {
            THTMLog(@"❌ Lỗi mạng: %@ — Mã: %ld", error.localizedDescription, (long)error.code);
            safeCompletion(nil);
            return;
        }
        
        NSInteger statusCode = response.statusCode;
        THTMLog(@"📥 Mã trạng thái: %ld", (long)statusCode);
        
        if (statusCode != 200) {
            NSString *respStr = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"(no body)";
            THTMLog(@"⚠️ Phản hồi lỗi: %@", respStr);
            safeCompletion(nil);
            return;
        }
        
        if (!data) {
            THTMLog(@"❌ Không có dữ liệu trả về");
            safeCompletion(nil);
            return;
        }
        
        NSError *parseError = nil;
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:&parseError];
        
        if (parseError || ![json isKindOfClass:[NSDictionary class]]) {
            THTMLog(@"❌ Lỗi phân tích JSON: %@", parseError.localizedDescription ?: @"Không phải dictionary");
            safeCompletion(nil);
            return;
        }
        
        NSDictionary *apiError = json[@"error"];
        if (apiError) {
            THTMLog(@"❌ Lỗi API: %@ (%ld)", apiError[@"message"], [apiError[@"code"] integerValue]);
            safeCompletion(nil);
            return;
        }
        
        NSArray *translations = json[@"data"][@"translations"];
        if (![translations isKindOfClass:[NSArray class]] || translations.count == 0) {
            THTMLog(@"⚠️ Không có bản dịch nào");
            safeCompletion(nil);
            return;
        }
        
        NSString *translatedText = translations[0][@"translatedText"];
        if (![translatedText isKindOfClass:[NSString class]] || translatedText.length == 0) {
            THTMLog(@"⚠️ Bản dịch rỗng");
            safeCompletion(nil);
            return;
        }
        
        // Decode HTML entities còn sót
        translatedText = [translatedText stringByReplacingOccurrencesOfString:@"&#39;" withString:@"'"];
        translatedText = [translatedText stringByReplacingOccurrencesOfString:@"&quot;" withString:@"\""];
        translatedText = [translatedText stringByReplacingOccurrencesOfString:@"&amp;" withString:@"&"];
        translatedText = [translatedText stringByReplacingOccurrencesOfString:@"&lt;" withString:@"<"];
        translatedText = [translatedText stringByReplacingOccurrencesOfString:@"&gt;" withString:@">"];
        
        THTMLog(@"✅ Dịch thành công: '%@'", translatedText);
        [gCache setObject:translatedText forKey:cacheKey];
        safeCompletion(translatedText);
    }] resume];
}
/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

// [Start fdsan_fd_struct]
#include <cerrno>
#include <cstdio>
#include <fcntl.h>
#include <unistd.h>

#include <utility>

struct FdsanFd {
    FdsanFd() = default;

    explicit FdsanFd(int fd)
    {
        Reset(fd);
    }

    FdsanFd(const FdsanFd& copy) = delete;
    FdsanFd(FdsanFd&& move)
    {
        *this = std::move(move);
    }

    ~FdsanFd()
    {
        Reset();
    }

    FdsanFd& operator=(const FdsanFd& copy) = delete;
    FdsanFd& operator=(FdsanFd&& move)
    {
        if (this == &move) {
            return *this;
        }
        Reset();
        if (move.fd != -1) {
            fd = move.fd;
            move.fd = -1;
            ExchangeTag(fd, move.Tag(), Tag());
        }
        return *this;
    }

    int Get() const
    {
        return fd;
    }

    void Reset(int newFd = -1)
    {
        if (fd != -1) {
            Close(fd, Tag());
            fd = -1;
        }
        if (newFd != -1) {
            fd = newFd;
            ExchangeTag(fd, 0, Tag());
        }
    }

  private:
    int fd = -1;

    uint64_t Tag() const
    {
        return reinterpret_cast<uint64_t>(this);
    }

    static void ExchangeTag(int fdHandle, uint64_t oldTag, uint64_t newTag)
    {
        if (&fdsan_exchange_owner_tag) {
            fdsan_exchange_owner_tag(fdHandle, oldTag, newTag);
        }
    }

    static int Close(int fdHandle, uint64_t tag)
    {
        if (&fdsan_close_with_tag) {
            return fdsan_close_with_tag(fdHandle, tag);
        }
        return -1;
    }
};
// [End fdsan_fd_struct]

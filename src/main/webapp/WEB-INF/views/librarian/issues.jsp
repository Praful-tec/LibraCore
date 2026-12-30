<%@ page pageEncoding="UTF-8" contentType="text/html; charset=UTF-8" %>
<%@ taglib prefix="c" uri="jakarta.tags.core" %>

<c:set var="pageTitle" value="Transactions"/>

<%@ include file="../shared/open.jspf" %>

<div class="page-header">
    <div>
        <div class="eyebrow">CIRCULATION DESK</div>
        <h1>Loans &amp; Returns</h1>
        <p>Manage book circulation and member borrowing.</p>
    </div>

    <span class="panel-tag">
        <c:out value="${overdue.size()}"/> OVERDUE
    </span>
</div>

<!-- ISSUE BOOK SECTION -->

<section class="panel">

    <div class="panel-heading">
        <div>
            <h2>Issue a Book</h2>
            <p>Assign an available book to a registered student.</p>
        </div>
    </div>

    <form method="post"
          action="${pageContext.request.contextPath}/librarian/issues/issue">

        <input type="hidden"
               name="csrfToken"
               value="${sessionScope.csrfToken}"/>

        <div class="form-grid">

            <!-- MEMBER SELECTION -->

            <div class="form-group">
                <label for="memberId">Select Member</label>

                <select name="memberId"
                        id="memberId"
                        required>

                    <option value="">Choose a student</option>

                    <c:forEach items="${members}" var="member">

                        <c:if test="${member.status == 'ACTIVE'}">

                            <option value="${member.id}">
                                <c:out value="${member.name}"/>
                                -
                                <c:out value="${member.membershipId}"/>
                            </option>

                        </c:if>

                    </c:forEach>

                </select>
            </div>

            <!-- BOOK SELECTION -->

            <div class="form-group">
                <label for="bookId">Select Book</label>

                <select name="bookId"
                        id="bookId"
                        required>

                    <option value="">Choose an available book</option>

                    <c:forEach items="${books}" var="book">

                        <c:if test="${book.availableCopies > 0}">

                            <option value="${book.id}">
                                <c:out value="${book.title}"/>
                                -
                                <c:out value="${book.author}"/>
                                (Available:
                                <c:out value="${book.availableCopies}"/>)
                            </option>

                        </c:if>

                    </c:forEach>

                </select>
            </div>

        </div>

        <div class="form-actions">

            <p>
                <strong>Loan Duration:</strong>
                14 days from the issue date.
            </p>

            <button type="submit" class="btn btn-primary">
                Issue Book
            </button>

        </div>

    </form>

</section>


<!-- TRANSACTION HISTORY -->

<section class="panel table-panel">

    <div class="panel-heading">
        <div>
            <h2>Transactions</h2>
            <p>
                <c:out value="${issues.size()}"/>
                circulation records
            </p>
        </div>
    </div>

    <div class="table-scroll">

        <table>

            <thead>
                <tr>
                    <th>STUDENT</th>
                    <th>BOOK</th>
                    <th>DATE BORROWED</th>
                    <th>DUE DATE</th>
                    <th>STATUS</th>
                    <th></th>
                </tr>
            </thead>

            <tbody>

                <c:forEach items="${issues}" var="loan">

                    <tr>

                        <td>
                            <div class="table-person">
                                <span class="avatar tiny">♙</span>

                                <div>
                                    <b>
                                        <c:out value="${loan.memberName}"/>
                                    </b>

                                    <small class="table-sub">
                                        <c:out value="${loan.memberEmail}"/>
                                    </small>
                                </div>
                            </div>
                        </td>

                        <td>
                            <c:out value="${loan.bookTitle}"/>
                        </td>

                        <td>
                            <c:out value="${loan.issueDate}"/>
                        </td>

                        <td>
                            <c:out value="${loan.dueDate}"/>
                        </td>

                        <td>
                            <span class="status ${loan.status == 'OVERDUE' ? 'overdue' : loan.status == 'RETURNED' ? 'returned' : 'issued'}">

                                <c:out value="${loan.status}"/>

                            </span>
                        </td>

                        <td>

                            <c:if test="${loan.status != 'RETURNED'}">

                                <form method="post"
                                      action="${pageContext.request.contextPath}/librarian/issues/return"
                                      data-confirm="Confirm that this book has physically been returned?">

                                    <input type="hidden"
                                           name="csrfToken"
                                           value="${sessionScope.csrfToken}"/>

                                    <input type="hidden"
                                           name="issueId"
                                           value="${loan.id}"/>

                                    <button class="btn btn-outline btn-sm">
                                        Record Return
                                    </button>

                                </form>

                            </c:if>

                        </td>

                    </tr>

                </c:forEach>

            </tbody>

        </table>

    </div>

    <c:if test="${empty issues}">
        <div class="empty-inline">
            No circulation records yet.
        </div>
    </c:if>

</section>

<%@ include file="../shared/close.jspf" %>